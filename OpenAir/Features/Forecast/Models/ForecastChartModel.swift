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
        case .precipitationChance: .openAirGray
        case .precipitationAmount: .openAirBlue
        case .wind: .openAirTeal
        case .gust: .purple
        }
    }

    var lineStyle: StrokeStyle {
        lineStyle(itemCount: 0)
    }

    func lineStyle(itemCount: Int) -> StrokeStyle {
        let width: CGFloat = (self == .precipitationChance && itemCount > 48) ? 1.75 : 2.25
        return StrokeStyle(lineWidth: width, lineCap: .round, dash: self == .gust ? [5, 3] : [])
    }

    static let defaults: Set<Self> = [.temperature, .dewPoint, .precipitationChance, .precipitationAmount]

    func value(for item: ForecastTimelineItem) -> Double? {
        switch self {
        case .temperature: item.unit.chartValue(item.weather.temperatureFahrenheit(for: item.temperatureSource))
        case .dewPoint: item.dewPoint
        case .precipitationChance: min(max(item.weather.precipitationChance, 0), 1)
        case .precipitationAmount: item.weather.precipitationAmountInches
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

extension PrecipitationKind {
    var label: String {
        switch self {
        case .rain: String(localized: "Rain")
        case .snow: String(localized: "Snow")
        case .mixed: String(localized: "Wintry mix")
        }
    }

    var color: Color {
        switch self {
        case .rain: .openAirBlue
        case .snow:
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 0.66, green: 0.73, blue: 1.0, alpha: 1.0)
                    : UIColor(red: 0.36, green: 0.43, blue: 0.78, alpha: 1.0)
            })
        case .mixed: .indigo
        }
    }
}

struct ForecastPrecipitationInterval: Identifiable {
    let start: Date
    let end: Date
    let inches: Double
    let kind: PrecipitationKind
    let isSnowfallDepth: Bool

    var id: String { "\(start.timeIntervalSince1970)-\(kind.rawValue)-\(isSnowfallDepth)-\(inches)" }

    init(start: Date, end: Date, inches: Double, kind: PrecipitationKind = .rain, isSnowfallDepth: Bool = false) {
        self.start = start
        self.end = end
        self.inches = inches
        self.kind = kind
        self.isSnowfallDepth = isSnowfallDepth
    }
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
    let snowfallHours: [ForecastPrecipitationInterval]
    let wetHours: [ForecastPrecipitationInterval]
    let amountBars: [ForecastPrecipitationInterval]
    let snowfallBars: [ForecastPrecipitationInterval]
    let amountBucketHours: Int
    let amountScaleMaximum: Double
    let presentPrecipitationKinds: [PrecipitationKind]
    let itemCount: Int
    let rangePrecipitationTotalInches: Double?
    let rangeSnowfallTotalInches: Double?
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
        self.itemCount = items.count
        let showsAmounts = metrics.contains(.precipitationAmount)
        self.showsAmounts = showsAmounts
        let hourlyAmounts: [ForecastPrecipitationInterval] = showsAmounts ? items.compactMap { item in
            ForecastMetric.precipitationAmount.value(for: item).map {
                ForecastPrecipitationInterval(
                    start: item.date,
                    end: item.date.addingTimeInterval(3600),
                    inches: $0,
                    kind: item.weather.resolvedPrecipitationKind ?? .rain
                )
            }
        } : []
        self.hourlyAmounts = hourlyAmounts
        let snowfallHours: [ForecastPrecipitationInterval] = showsAmounts ? items.compactMap { item in
            guard let amount = item.weather.snowfallAmountInches, amount > 0 else { return nil }
            return ForecastPrecipitationInterval(
                start: item.date,
                end: item.date.addingTimeInterval(3600),
                inches: amount,
                kind: .snow,
                isSnowfallDepth: true
            )
        } : []
        self.snowfallHours = snowfallHours
        let wetHours = hourlyAmounts.filter { $0.inches > 0 }
        self.wetHours = wetHours
        let bucketHours = Self.amountBucketHours(for: items.count)
        self.amountBucketHours = bucketHours
        let amountBars = Self.bucketedIntervals(
            from: hourlyAmounts,
            anchor: items.first?.date,
            bucketHours: bucketHours
        )
        self.amountBars = amountBars
        let snowfallBars = Self.bucketedIntervals(
            from: snowfallHours,
            anchor: items.first?.date,
            bucketHours: bucketHours
        )
        self.snowfallBars = snowfallBars
        self.presentPrecipitationKinds = PrecipitationKind.allCases.filter { kind in
            (amountBars + snowfallBars).contains { $0.kind == kind }
        }
        amountScaleMaximum = Self.amountScaleMaximum(for: amountBars + snowfallBars, unit: precipitationUnit)
        rangePrecipitationTotalInches = hourlyAmounts.isEmpty ? nil : hourlyAmounts.reduce(0) { $0 + $1.inches }
        rangeSnowfallTotalInches = snowfallHours.isEmpty ? nil : snowfallHours.reduce(0) { $0 + $1.inches }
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
            ticks = [0, top * 0.25, top * 0.5, top * 0.75, top]
        case .wind:
            let step = Self.roundedUp(max((values.max() ?? 0) / 4, 5))
            let top = step * 4
            yDomain = 0...top
            ticks = Array(stride(from: 0, through: top, by: step))
        }
    }

    var hasAccumulation: Bool { !wetHours.isEmpty || !snowfallHours.isEmpty }
    var showsChart: Bool { !series.isEmpty || hasAccumulation }
    var showsChance: Bool { series.contains { $0.metric == .precipitationChance } }

    var showsSecondaryAmountScale: Bool { showsChance && hasAccumulation }

    func amountPlotValue(inches: Double) -> Double {
        let depth = precipitationUnit.converted(fromInches: inches)
        return showsSecondaryAmountScale ? depth / amountScaleMaximum : depth
    }

    private static func amountScaleMaximum(
        for intervals: [ForecastPrecipitationInterval],
        unit: ForecastPrecipitationUnit
    ) -> Double {
        let maximumInches = intervals.map(\.inches).max() ?? 0
        return roundedUp(max(unit.converted(fromInches: maximumInches), unit.minimumScaleMaximum))
    }

    func label(for tick: Double) -> String {
        switch kind {
        case .temperature: "\(Int(tick.rounded()))\(unit.symbol)"
        case .wind: String(localized: "\(Int(tick.rounded())) mph")
        case .precipitation:
            showsChance ? tick.formatted(.percent.precision(.fractionLength(0))) : precipitationUnit.axisLabel(tick)
        }
    }

    private static func amountBucketHours(for itemCount: Int) -> Int {
        switch itemCount {
        case ...48: 1
        case ...120: 3
        default: 6
        }
    }

    private static func bucketedIntervals(
        from hourlyAmounts: [ForecastPrecipitationInterval],
        anchor: Date?,
        bucketHours: Int
    ) -> [ForecastPrecipitationInterval] {
        guard bucketHours > 1, let anchor else {
            return hourlyAmounts.filter { $0.inches > 0 }
        }
        let bucketDuration = TimeInterval(bucketHours * 3600)
        var buckets: [Int: [ForecastPrecipitationInterval]] = [:]
        for interval in hourlyAmounts {
            let bucketIndex = Int(floor(interval.start.timeIntervalSince(anchor) / bucketDuration))
            buckets[bucketIndex, default: []].append(interval)
        }
        return buckets.keys.sorted().compactMap { index in
            guard let intervals = buckets[index] else { return nil }
            let totalInches = intervals.reduce(0) { $0 + $1.inches }
            guard totalInches > 0 else { return nil }
            var totalsByKind: [PrecipitationKind: Double] = [:]
            for interval in intervals where interval.inches > 0 {
                totalsByKind[interval.kind, default: 0] += interval.inches
            }
            let dominantKind = totalsByKind.max { lhs, rhs in
                if lhs.value != rhs.value {
                    return lhs.value < rhs.value
                }
                return lhs.key.rawValue < rhs.key.rawValue
            }?.key ?? .rain
            let start = anchor.addingTimeInterval(Double(index) * bucketDuration)
            return ForecastPrecipitationInterval(
                start: start,
                end: start.addingTimeInterval(bucketDuration),
                inches: totalInches,
                kind: dominantKind,
                isSnowfallDepth: intervals.allSatisfy(\.isSnowfallDepth)
            )
        }
    }

    private static func roundedUp(_ value: Double) -> Double {
        let magnitude = pow(10, floor(log10(value)))
        return [1.0, 2, 2.5, 5, 10].map { $0 * magnitude }.first { $0 >= value } ?? value
    }
}
