import Foundation
import SwiftUI

enum ForecastPlotKind: CaseIterable, Identifiable {
    case temperature
    case precipitation
    case wind

    var id: Self { self }

    var title: String {
        switch self {
        case .temperature: String(localized: "Temperature")
        case .precipitation: String(localized: "Precipitation")
        case .wind: String(localized: "Wind")
        }
    }
}

enum ForecastMetric: String, CaseIterable, Codable, Identifiable, Sendable {
    case temperature
    case dewPoint
    case precipitationChance
    case precipitationAmount
    case wind
    case gust

    var id: Self { self }

    static var precipitationAmountTitle: String { String(localized: "Precipitation amount") }

    var kind: ForecastPlotKind {
        switch self {
        case .temperature, .dewPoint: .temperature
        case .precipitationChance, .precipitationAmount: .precipitation
        case .wind, .gust: .wind
        }
    }

    func title(for temperatureSource: TemperatureEvaluationSource) -> String {
        switch self {
        case .temperature: temperatureSource.temperatureLabel
        case .dewPoint: String(localized: "Dew point")
        case .precipitationChance: String(localized: "Precipitation chance")
        case .precipitationAmount: Self.precipitationAmountTitle
        case .wind: String(localized: "Sustained wind")
        case .gust: String(localized: "Wind gusts")
        }
    }

    func shortTitle(for temperatureSource: TemperatureEvaluationSource) -> String {
        switch self {
        case .precipitationChance: String(localized: "Chance")
        case .precipitationAmount: String(localized: "Hourly amount")
        default: title(for: temperatureSource)
        }
    }

    var color: Color {
        switch self {
        case .temperature: .openAirAmber
        case .dewPoint: .openAirBlue
        case .precipitationChance: .indigo
        case .precipitationAmount: .openAirBlue
        case .wind: .openAirTeal
        case .gust: .purple
        }
    }

    var lineStyle: StrokeStyle {
        StrokeStyle(lineWidth: 2.25, lineCap: .round, dash: self == .gust ? [5, 3] : [])
    }

    static let defaults: Set<Self> = [.temperature, .dewPoint, .precipitationChance, .precipitationAmount]

    func value(for item: ForecastTimelineItem) -> Double? {
        switch self {
        case .temperature: item.unit.chartValue(item.weather.temperatureFahrenheit(for: item.temperatureSource))
        case .dewPoint: item.dewPoint
        case .precipitationChance: item.isObservation ? nil : item.weather.precipitationChance
        case .precipitationAmount: item.isObservation ? nil : item.weather.precipitationAmountInches
        case .wind: item.weather.windMPH
        case .gust: item.weather.gustMPH
        }
    }

    func formattedValue(for item: ForecastTimelineItem, precipitationUnit: ForecastPrecipitationUnit) -> String? {
        guard let value = value(for: item) else { return nil }
        return switch self {
        case .temperature, .dewPoint: "\(Int(value.rounded()))\(item.unit.symbol)"
        case .precipitationChance: value.formatted(.percent.precision(.fractionLength(0)))
        case .precipitationAmount: precipitationUnit.formatted(inches: value)
        case .wind, .gust: String(localized: "\(Int(value.rounded())) mph")
        }
    }

    func referenceValues(for preferences: ComfortPreferences, unit: TemperatureUnit) -> [Double] {
        switch self {
        case .temperature:
            return [
                unit.chartValue(preferences.idealMinimumFahrenheit),
                unit.chartValue(preferences.idealMaximumFahrenheit)
            ]
        case .dewPoint: return [unit.chartValue(preferences.maximumDewPointFahrenheit)]
        case .precipitationChance: return [preferences.maximumRainChance]
        case .precipitationAmount: return []
        case .wind: return [preferences.maximumWindMPH]
        case .gust: return [preferences.maximumGustMPH]
        }
    }
}

enum ForecastPrecipitationUnit {
    case inches
    case millimeters

    init(locale: Locale) {
        self = locale.measurementSystem == .us ? .inches : .millimeters
    }

    var symbol: String { self == .inches ? "in" : "mm" }
    var minimumScaleMaximum: Double { self == .inches ? 0.1 : 2 }

    func converted(fromInches inches: Double) -> Double {
        self == .inches ? inches : inches * 25.4
    }

    func formatted(inches: Double) -> String {
        "\(amountLabel(inches: inches)) \(symbol)"
    }

    func amountLabel(inches: Double) -> String {
        let value = converted(fromInches: inches)
        let digits = self == .inches ? 2 : 1
        let precision = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...digits))
        let smallest = self == .inches ? 0.01 : 0.1
        if value > 0 && value < smallest {
            return "<\(smallest.formatted(precision))"
        }
        return value.formatted(precision)
    }

    func axisLabel(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...2)))) \(symbol)"
    }
}

struct ForecastPrecipitationInterval {
    let start: Date
    let end: Date
    let inches: Double

    func contains(_ date: Date) -> Bool { start <= date && date < end }
}

struct ForecastChartData {
    let items: [ForecastTimelineItem]
    let xDomain: ClosedRange<Date>
    let metrics: [ForecastMetric]
    let plots: [ForecastPlot]
    let statusSegments: [ForecastStatusSegment]
    let selectionReasonTexts: [String]

    init(
        items: [(weather: HourlyWeather, recommendation: Recommendation)],
        unit: TemperatureUnit,
        preferences: ComfortPreferences,
        readings: Set<ForecastMetric>,
        precipitationUnit: ForecastPrecipitationUnit,
        observationDate: Date? = nil
    ) {
        let items = items.map {
            ForecastTimelineItem(
                weather: $0.weather,
                status: $0.recommendation.status,
                reasons: $0.recommendation.reasons,
                unit: unit,
                temperatureSource: preferences.temperatureEvaluationSource,
                isObservation: $0.weather.date == observationDate
            )
        }
        let start = items.first?.date ?? .now
        self.items = items
        let xDomain = start...(items.last?.date ?? start).addingTimeInterval(3600)
        self.xDomain = xDomain
        let metrics = ForecastMetric.allCases.filter(readings.contains)
        self.metrics = metrics
        plots = ForecastPlotKind.allCases.compactMap { kind in
            let group = metrics.filter { $0.kind == kind }
            guard !group.isEmpty else { return nil }
            return ForecastPlot(
                kind: kind,
                metrics: group,
                items: items,
                unit: unit,
                precipitationUnit: precipitationUnit,
                preferences: preferences.normalized
            )
        }
        statusSegments = ForecastStatusSegment.segments(for: items)
        selectionReasonTexts = Set(items.map(\.reasonText)).sorted()
    }

    func nearestItem(to date: Date?) -> ForecastTimelineItem? {
        date.flatMap { items.nearest(to: $0) }
    }
}

struct ForecastPlot: Identifiable {
    struct Point: Identifiable {
        let date: Date
        let value: Double
        let seriesID: Int

        var id: Date { date }
    }

    struct Series: Identifiable {
        let metric: ForecastMetric
        let title: String
        let points: [Point]
        let references: [Double]

        var id: ForecastMetric { metric }
    }

    let kind: ForecastPlotKind
    let series: [Series]
    let yDomain: ClosedRange<Double>
    let ticks: [Double]
    let hourlyAmounts: [ForecastPrecipitationInterval]
    let amountPoints: [Point]
    let amountSizingLabels: [String]
    let hasAccumulation: Bool
    let amountScaleMaximum: Double
    let rangePrecipitationTotalInches: Double?
    let showsAmounts: Bool
    let precipitationUnit: ForecastPrecipitationUnit
    private let unit: TemperatureUnit

    var id: ForecastPlotKind { kind }

    init(
        kind: ForecastPlotKind,
        metrics: [ForecastMetric],
        items: [ForecastTimelineItem],
        unit: TemperatureUnit,
        precipitationUnit: ForecastPrecipitationUnit,
        preferences: ComfortPreferences
    ) {
        self.kind = kind
        self.unit = unit
        self.precipitationUnit = precipitationUnit
        let showsAmounts = metrics.contains(.precipitationAmount)
        self.showsAmounts = showsAmounts
        let hourlyAmounts: [ForecastPrecipitationInterval] = showsAmounts ? items.compactMap { item in
            ForecastMetric.precipitationAmount.value(for: item).map {
                ForecastPrecipitationInterval(start: item.date, end: item.date.addingTimeInterval(3600), inches: $0)
            }
        } : []
        self.hourlyAmounts = hourlyAmounts
        amountPoints = Self.amountPoints(for: hourlyAmounts, unit: precipitationUnit)
        let amountValues = Set(hourlyAmounts.map(\.inches))
        amountSizingLabels = Set(amountValues.map(precipitationUnit.formatted(inches:))).sorted()
        hasAccumulation = amountValues.contains { $0 > 0 }
        amountScaleMaximum = Self.amountScaleMaximum(for: hourlyAmounts, unit: precipitationUnit)
        rangePrecipitationTotalInches = hourlyAmounts.isEmpty ? nil : hourlyAmounts.reduce(0) { $0 + $1.inches }
        let showsChance = metrics.contains(.precipitationChance)
        series = metrics.filter { $0 != .precipitationAmount }.map { metric in
            var points: [Point] = []
            var seriesID = 0
            for item in items {
                guard let value = metric.value(for: item) else {
                    seriesID += 1
                    continue
                }
                if let previous = points.last, item.date.timeIntervalSince(previous.date) > 3600 {
                    seriesID += 1
                }
                points.append(.init(date: item.date, value: value, seriesID: seriesID))
            }
            return Series(
                metric: metric,
                title: metric.title(for: preferences.temperatureEvaluationSource),
                points: points,
                references: metric.referenceValues(for: preferences, unit: unit)
            )
        }

        let values = series.flatMap { $0.points.map(\.value) } + series.flatMap(\.references)
        switch kind {
        case .temperature:
            let low = values.min() ?? unit.chartValue(40)
            let high = values.max() ?? unit.chartValue(80)
            let step = Self.roundedUp(max((high - low) / 4, 2))
            let bottom = floor(low / step) * step
            let top = max(ceil(high / step) * step, bottom + step)
            yDomain = bottom...top
            ticks = Array(stride(from: bottom, through: top, by: step))
        case .precipitation:
            let top = showsChance ? 1 : amountScaleMaximum
            yDomain = 0...top
            ticks = [0, top / 2, top]
        case .wind:
            let step = Self.roundedUp(max((values.max() ?? 0) / 4, 5))
            let top = step * 4
            yDomain = 0...top
            ticks = Array(stride(from: 0, through: top, by: step))
        }
    }

    var showsChart: Bool { !series.isEmpty || hasAccumulation }
    var showsChance: Bool { series.contains { $0.metric == .precipitationChance } }

    private static func amountScaleMaximum(
        for intervals: [ForecastPrecipitationInterval],
        unit: ForecastPrecipitationUnit
    ) -> Double {
        let maximumInches = intervals.map(\.inches).max() ?? 0
        return roundedUp(max(unit.converted(fromInches: maximumInches), unit.minimumScaleMaximum))
    }

    private static func amountPoints(for hourlyAmounts: [ForecastPrecipitationInterval], unit: ForecastPrecipitationUnit) -> [Point] {
        var points: [Point] = []
        var seriesID = 0
        for (index, hour) in hourlyAmounts.enumerated() {
            let value = unit.converted(fromInches: hour.inches)
            points.append(Point(date: hour.start, value: value, seriesID: seriesID))
            let next = index + 1
            if next == hourlyAmounts.count || hourlyAmounts[next].start != hour.end {
                // Finish the last hour before a gap instead of connecting across missing data.
                points.append(Point(date: hour.end, value: value, seriesID: seriesID))
                seriesID += 1
            }
        }
        return points
    }

    func label(for tick: Double) -> String {
        switch kind {
        case .temperature: "\(Int(tick.rounded()))\(unit.symbol)"
        case .wind: String(localized: "\(Int(tick.rounded())) mph")
        case .precipitation:
            showsChance ? tick.formatted(.percent.precision(.fractionLength(0))) : precipitationUnit.axisLabel(tick)
        }
    }

    private static func roundedUp(_ value: Double) -> Double {
        let magnitude = pow(10, floor(log10(value)))
        return [1.0, 2, 2.5, 5, 10].map { $0 * magnitude }.first { $0 >= value } ?? value
    }
}
