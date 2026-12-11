import Foundation
import Testing
@testable import OpenAir

@Suite
struct ForecastChartDataTests {
    @Test
    func buildsConvertedTimelineItemsForTheFullForecastHorizon() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let sourceItems = (0..<HourlyForecastHorizon.hourCount).map { offset in
            forecastItem(
                date: start.addingTimeInterval(Double(offset) * 60 * 60),
                temperature: 68,
                dewPoint: 50
            )
        }

        let data = ForecastChartData(
            items: sourceItems,
            unit: .celsius,
            preferences: ComfortPreferences(),
            readings: [.temperature, .dewPoint],
            precipitationUnit: .inches
        )

        #expect(data.items.count == HourlyForecastHorizon.hourCount)
        #expect(ForecastMetric.temperature.value(for: data.items[0]) == 20)
        #expect(data.items[0].dewPoint == 10)
        #expect(data.xDomain.lowerBound == start)
        #expect(data.xDomain.upperBound == start.addingTimeInterval(Double(HourlyForecastHorizon.hourCount) * 60 * 60))
    }

    @Test
    func precomputesDomainsAndStatusSegments() throws {
        var preferences = ComfortPreferences()
        preferences.idealMinimumFahrenheit = 55
        preferences.idealMaximumFahrenheit = 75
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let sourceItems = [
            forecastItem(date: start, temperature: 60, dewPoint: 45, status: .open),
            forecastItem(
                date: start.addingTimeInterval(60 * 60),
                temperature: 80,
                dewPoint: 65,
                status: .keepClosed
            )
        ]

        let data = ForecastChartData(
            items: sourceItems,
            unit: .fahrenheit,
            preferences: preferences,
            readings: [.temperature, .dewPoint],
            precipitationUnit: .inches
        )

        let plot = try #require(data.plots.first)
        #expect(plot.series.first?.references == [55, 75])
        #expect(plot.yDomain.lowerBound <= 45)
        #expect(plot.yDomain.upperBound >= 80)
        #expect(data.statusSegments.count == 2)
    }

    @Test
    func findsNearestItemForSelectionDate() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let sourceItems = [
            forecastItem(date: start, temperature: 60, dewPoint: 45),
            forecastItem(
                date: start.addingTimeInterval(60 * 60),
                temperature: 62,
                dewPoint: 47
            )
        ]
        let data = ForecastChartData(
            items: sourceItems,
            unit: .fahrenheit,
            preferences: ComfortPreferences(),
            readings: [.temperature, .dewPoint],
            precipitationUnit: .inches
        )

        let selected = try #require(
            data.nearestItem(to: start.addingTimeInterval(50 * 60))
        )

        #expect(selected.date == start.addingTimeInterval(60 * 60))
    }

    @Test(arguments: [TemperatureEvaluationSource.actual, .feelsLike])
    func plotsOnlyTheConfiguredTemperatureBesideDewPoint(source: TemperatureEvaluationSource) throws {
        var preferences = ComfortPreferences()
        preferences.temperatureEvaluationSource = source
        let data = ForecastChartData(
            items: [forecastItem(date: .now, temperature: 62, apparentTemperature: 48, dewPoint: 50)],
            unit: .fahrenheit,
            preferences: preferences,
            readings: [.temperature, .dewPoint],
            precipitationUnit: .inches
        )

        let plot = try #require(data.plots.first)
        #expect(data.plots.count == 1)
        #expect(plot.series.map(\.metric) == [.temperature, .dewPoint])
        #expect(plot.series.first?.title == source.temperatureLabel)
        #expect(plot.series.compactMap { $0.points.first?.value } == [source == .actual ? 62 : 48, 50])
        #expect(ForecastMetric.temperature.formattedValue(for: data.items[0], precipitationUnit: .inches) == (source == .actual ? "62°F" : "48°F"))
        #expect(plot.series.first?.references.count == 2)
    }

    @Test(arguments: [true, false])
    func plotsHourlyAmountsWithoutBridgingGaps(showsChance: Bool) throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let hours: [(offset: Int, amount: Double?)] = [
            (0, 0.5), (1, 0), (2, 0.375), (3, 0.25), (4, nil),
            (5, 0.5), (6, 0), (7, 0.25), (9, 0.125)
        ]
        let items = hours.map { hour in
            forecastItem(
                date: start.addingTimeInterval(Double(hour.offset) * 3600),
                temperature: 60,
                dewPoint: 50,
                chance: hour.amount == 0 ? 0.2 : 0.8,
                amount: hour.amount
            )
        }
        let data = ForecastChartData(
            items: items,
            unit: .fahrenheit,
            preferences: ComfortPreferences(),
            readings: showsChance ? [.precipitationChance, .precipitationAmount] : [.precipitationAmount],
            precipitationUnit: .inches,
            observationDate: start
        )
        let plot = try #require(data.plots.first)

        #expect(data.plots.count == 1)
        #expect(plot.kind == .precipitation)
        #expect(plot.showsChance == showsChance)
        if showsChance {
            #expect(plot.label(for: plot.yDomain.upperBound) == 1.0.formatted(.percent))
            #expect(plot.series.first?.title == ForecastMetric.precipitationChance.title(for: .actual))
            #expect(plot.series.first?.points.map(\.date) == items.dropFirst().map(\.weather.date))
        }
        #expect(plot.hourlyAmounts.map(\.inches) == [0, 0.375, 0.25, 0.5, 0, 0.25, 0.125])
        #expect(plot.wetHours.map(\.start) == [2, 3, 5, 7, 9].map { start.addingTimeInterval(Double($0) * 3600) })
        #expect(plot.wetHours.map(\.inches) == [0.375, 0.25, 0.5, 0.25, 0.125])
        #expect(plot.wetHours.allSatisfy { $0.end.timeIntervalSince($0.start) == 3600 })
        #expect(plot.amountScaleMaximum == 0.5)
        #expect(plot.showsSecondaryAmountScale == showsChance)
        #expect(plot.amountPlotValue(inches: 0.25) == (showsChance ? 0.5 : 0.25))
        #expect(plot.rangePrecipitationTotalInches == 1.5)
    }

    @Test
    func amountOnlyUsesTheDepthScale() throws {
        let item = forecastItem(date: .now, temperature: 65, dewPoint: 50, amount: 0.08)
        let data = ForecastChartData(
            items: [item],
            unit: .fahrenheit,
            preferences: ComfortPreferences(),
            readings: [.precipitationAmount],
            precipitationUnit: .inches
        )
        let plot = try #require(data.plots.first)

        #expect(plot.label(for: plot.yDomain.upperBound) == ForecastPrecipitationUnit.inches.axisLabel(0.1))
        #expect(plot.hourlyAmounts.first?.inches == 0.08)
        #expect(plot.wetHours.map(\.inches) == [0.08])
        #expect(plot.showsChart)
        #expect(plot.rangePrecipitationTotalInches == 0.08)
    }

    @Test(arguments: [0, nil] as [Double?])
    func rangeTotalDistinguishesDryFromUnavailable(amount: Double?) throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let data = ForecastChartData(
            items: [
                forecastItem(date: start, temperature: 65, dewPoint: 50, amount: 0.25),
                forecastItem(date: start.addingTimeInterval(3600), temperature: 65, dewPoint: 50, amount: amount)
            ],
            unit: .fahrenheit,
            preferences: ComfortPreferences(),
            readings: [.precipitationAmount],
            precipitationUnit: .inches,
            observationDate: start
        )
        let plot = try #require(data.plots.first)

        #expect(plot.rangePrecipitationTotalInches == amount)
        #expect(!plot.showsChart)
    }

    @Test
    func tracePrecipitationDoesNotDisplayAsZero() {
        #expect(ForecastPrecipitationUnit.inches.formatted(inches: 0.001).hasPrefix("<"))
        #expect(ForecastPrecipitationUnit.millimeters.formatted(inches: 0.001).hasPrefix("<"))
        #expect(!ForecastPrecipitationUnit.inches.formatted(inches: 0).hasPrefix("<"))
    }

    @Test
    func sharedWindScaleKeepsGapsInGustForecast() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let data = ForecastChartData(
            items: [
                forecastItem(date: start, temperature: 60, dewPoint: 50, gust: 15),
                forecastItem(date: start.addingTimeInterval(3600), temperature: 60, dewPoint: 50),
                forecastItem(date: start.addingTimeInterval(7200), temperature: 60, dewPoint: 50, gust: 28)
            ],
            unit: .fahrenheit,
            preferences: ComfortPreferences(),
            readings: [.wind, .gust],
            precipitationUnit: .inches
        )

        let plot = try #require(data.plots.first)
        #expect(data.plots.count == 1)
        #expect(plot.series.map(\.metric) == [.wind, .gust])
        #expect(plot.series[0].points.count == 3)
        let gusts = plot.series[1].points
        #expect(gusts.map(\.value) == [15, 28])
        #expect(Set(gusts.map(\.seriesID)).count == 2)
    }

    @Test
    func tenDayPrecipitationBucketsIntoSixHourIntervalsAndTracksDominantKind() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let items = (0..<240).map { offset in
            let amount: Double
            let kind: PrecipitationKind?
            if (6..<12).contains(offset) {
                amount = offset < 8 ? 0.05 : 0.10
                kind = offset < 8 ? .rain : .snow
            } else if offset == 24 {
                amount = 0.25
                kind = .rain
            } else {
                amount = 0
                kind = nil
            }
            return forecastItem(
                date: start.addingTimeInterval(Double(offset) * 3600),
                temperature: 34,
                dewPoint: 30,
                chance: amount > 0 ? 0.8 : 0.1,
                amount: amount,
                precipitationKind: kind
            )
        }
        let data = ForecastChartData(
            items: items,
            unit: .fahrenheit,
            preferences: ComfortPreferences(),
            readings: [.precipitationChance, .precipitationAmount],
            precipitationUnit: .inches
        )

        let plot = try #require(data.plots.first)
        #expect(plot.amountBucketHours == 6)
        #expect(plot.amountBars.count == 2)
        #expect(abs(plot.amountBars[0].inches - 0.5) < 0.0001)
        #expect(plot.amountBars[0].kind == .snow)
        #expect(abs(plot.amountBars[1].inches - 0.25) < 0.0001)
        #expect(plot.amountBars[1].kind == .rain)
        #expect(plot.presentPrecipitationKinds == [.rain, .snow])
        #expect(plot.amountScaleMaximum == 0.5)
        #expect(abs((plot.rangePrecipitationTotalInches ?? 0) - 0.75) < 0.0001)
    }

    @Test
    func fiveDayPrecipitationBucketsIntoThreeHourIntervals() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let items = (0..<120).map { offset in
            forecastItem(
                date: start.addingTimeInterval(Double(offset) * 3600),
                temperature: 50,
                dewPoint: 45,
                chance: 0.5,
                amount: offset < 3 ? 0.1 : 0
            )
        }
        let data = ForecastChartData(
            items: items,
            unit: .fahrenheit,
            preferences: ComfortPreferences(),
            readings: [.precipitationAmount],
            precipitationUnit: .inches
        )

        let plot = try #require(data.plots.first)
        #expect(plot.amountBucketHours == 3)
        #expect(plot.amountBars.count == 1)
        #expect(abs(plot.amountBars[0].inches - 0.3) < 0.0001)
    }

    @Test
    func snowAndRainDifferInKindAndColorFromChance() {
        let snowWeather = HourlyWeather(
            date: .now,
            temperatureFahrenheit: 30,
            dewPointFahrenheit: 28,
            precipitationChance: 0.7,
            precipitationAmountInches: 0.1,
            isPrecipitating: true,
            isThunderstorm: false,
            windMPH: 8,
            gustMPH: nil,
            symbolName: "cloud.snow.fill"
        )
        #expect(snowWeather.resolvedPrecipitationKind == .snow)
        #expect(ForecastMetric.precipitationChance.color != PrecipitationKind.rain.color)
        #expect(ForecastMetric.precipitationChance.color != PrecipitationKind.snow.color)
        #expect(PrecipitationKind.rain.color != PrecipitationKind.snow.color)
    }

    private func forecastItem(
        date: Date,
        temperature: Double,
        apparentTemperature: Double? = nil,
        dewPoint: Double,
        status: RecommendationStatus = .open,
        gust: Double? = nil,
        chance: Double = 0,
        amount: Double? = nil,
        precipitationKind: PrecipitationKind? = nil
    ) -> (weather: HourlyWeather, recommendation: Recommendation) {
        (
            weather: HourlyWeather(
                date: date,
                temperatureFahrenheit: temperature,
                apparentTemperatureFahrenheit: apparentTemperature,
                dewPointFahrenheit: dewPoint,
                precipitationChance: chance,
                precipitationAmountInches: amount,
                precipitationKind: precipitationKind,
                isPrecipitating: false,
                isThunderstorm: false,
                windMPH: 0,
                gustMPH: gust,
                symbolName: "sun.max"
            ),
            recommendation: Recommendation(status: status, reasons: [])
        )
    }
}
