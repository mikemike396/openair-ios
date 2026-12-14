import CoreLocation
import Foundation
import WeatherKit

nonisolated protocol WeatherProviding: Sendable {
    func fetchWeather(for place: SavedPlace) async throws -> WeatherSnapshot
}

@MainActor
struct WeatherKitClient: WeatherProviding {
    private let service = WeatherService.shared

    @MainActor
    func fetchWeather(for place: SavedPlace) async throws -> WeatherSnapshot {
        let startDate = Date()
        let endDate = HourlyForecastHorizon.endDate(from: startDate)
        let location = place.coordinate.clLocation
        async let daily = try? service.weather(for: location, including: .daily)
        async let timeZoneIdentifier = resolveTimeZoneIdentifier(for: place)
        let weather = try await service.weather(
            for: location,
            including: .current, .hourly(startDate: startDate, endDate: endDate)
        )
        let currentHourForecast = weather.1.forecast.min {
            abs($0.date.timeIntervalSince(weather.0.date))
                < abs($1.date.timeIntervalSince(weather.0.date))
        }
        let current = map(
            date: weather.0.date,
            temperature: weather.0.temperature,
            apparentTemperature: weather.0.apparentTemperature,
            dewPoint: weather.0.dewPoint,
            precipitationChance: currentHourForecast?.precipitationChance ?? 0,
            precipitationAmountInches: currentHourForecast?.precipitationAmount.converted(to: .inches).value,
            snowfallAmountInches: currentHourForecast?.snowfallAmount.converted(to: .inches).value,
            condition: weather.0.condition,
            wind: weather.0.wind,
            symbolName: weather.0.symbolName
        )
        let hourly = weather.1.forecast.prefix(HourlyForecastHorizon.hourCount).map {
            map(
                date: $0.date,
                temperature: $0.temperature,
                apparentTemperature: $0.apparentTemperature,
                dewPoint: $0.dewPoint,
                precipitationChance: $0.precipitationChance,
                precipitationAmountInches: $0.precipitationAmount.converted(to: .inches).value,
                snowfallAmountInches: $0.snowfallAmount.converted(to: .inches).value,
                condition: $0.condition,
                wind: $0.wind,
                symbolName: $0.symbolName
            )
        }
        let dailyPrecipitation = await daily?.forecast.map {
            DailyPrecipitation(
                date: $0.date,
                amountInches: $0.precipitationAmountByType.precipitation.converted(to: .inches).value,
                snowfallAmountInches: $0.precipitationAmountByType.snowfallAmount.amount.converted(to: .inches).value
            )
        }
        return WeatherSnapshot(
            locationName: place.name,
            coordinate: place.coordinate,
            fetchedAt: .now,
            current: current,
            hourly: Array(hourly),
            timeZoneIdentifier: await timeZoneIdentifier,
            dailyPrecipitation: dailyPrecipitation
        )
    }

    private func resolveTimeZoneIdentifier(for place: SavedPlace) async -> String? {
        if let identifier = place.timeZoneIdentifier { return identifier }
        return await LocationClient.reverseGeocodedPlace(for: place.coordinate)?.timeZoneIdentifier
    }

    private func map(
        date: Date,
        temperature: Measurement<UnitTemperature>,
        apparentTemperature: Measurement<UnitTemperature>,
        dewPoint: Measurement<UnitTemperature>,
        precipitationChance: Double,
        precipitationAmountInches: Double? = nil,
        snowfallAmountInches: Double? = nil,
        condition: WeatherCondition,
        wind: Wind,
        symbolName: String
    ) -> HourlyWeather {
        let conditionText = String(describing: condition).lowercased()
        let thunder = conditionText.contains("thunder") || conditionText.contains("storm")
        let precipitating = ["rain", "drizzle", "snow", "sleet", "flurr", "wintry"].contains {
            conditionText.contains($0)
        }
        let precipitationKind = Self.precipitationKind(
            conditionText: conditionText,
            precipitationAmountInches: precipitationAmountInches
        )
        return HourlyWeather(
            date: date,
            temperatureFahrenheit: temperature.converted(to: .fahrenheit).value,
            apparentTemperatureFahrenheit: apparentTemperature.converted(to: .fahrenheit).value,
            dewPointFahrenheit: dewPoint.converted(to: .fahrenheit).value,
            precipitationChance: precipitationChance,
            precipitationAmountInches: precipitationAmountInches,
            snowfallAmountInches: snowfallAmountInches,
            precipitationKind: precipitationKind,
            isPrecipitating: precipitating,
            isThunderstorm: thunder,
            windMPH: wind.speed.converted(to: .milesPerHour).value,
            gustMPH: wind.gust?.converted(to: .milesPerHour).value,
            symbolName: symbolName
        )
    }

    private static func precipitationKind(
        conditionText: String,
        precipitationAmountInches: Double?
    ) -> PrecipitationKind? {
        if conditionText.contains("sleet")
            || conditionText.contains("freezing")
            || conditionText.contains("wintry")
            || conditionText.contains("hail")
        {
            return .mixed
        }
        if conditionText.contains("snow") || conditionText.contains("flurr") {
            return .snow
        }
        if conditionText.contains("rain")
            || conditionText.contains("drizzle")
            || conditionText.contains("thunder")
            || conditionText.contains("storm")
        {
            return .rain
        }
        if (precipitationAmountInches ?? 0) > 0 {
            return .rain
        }
        return nil
    }
}

@MainActor
struct PreviewWeatherClient: WeatherProviding {
    var snapshot = WeatherSnapshot.preview
    var error: (any Error)?

    @MainActor
    func fetchWeather(for place: SavedPlace) async throws -> WeatherSnapshot {
        if let error { throw error }
        return WeatherSnapshot(
            locationName: place.name,
            coordinate: place.coordinate,
            fetchedAt: snapshot.fetchedAt,
            current: snapshot.current,
            hourly: snapshot.hourly,
            timeZoneIdentifier: place.timeZoneIdentifier ?? snapshot.timeZoneIdentifier,
            dailyPrecipitation: snapshot.dailyPrecipitation
        )
    }
}

extension WeatherSnapshot {
    static var preview: WeatherSnapshot {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .hour, for: .now)?.start ?? .now
        let values: [(Double, Double, Double, Double, String)] = [
            (64, 52, 0.05, 5, "sun.max.fill"),
            (66, 54, 0.05, 6, "sun.max.fill"),
            (69, 57, 0.10, 7, "sun.max.fill"),
            (74, 62, 0.25, 9, "cloud.sun.fill"),
            (78, 65, 0.35, 12, "cloud.fill"),
            (82, 69, 0.45, 16, "cloud.rain.fill"),
            (76, 64, 0.15, 10, "cloud.sun.fill"),
            (71, 58, 0.05, 7, "moon.stars.fill"),
            (67, 55, 0.05, 4, "moon.stars.fill")
        ]
        let hourly = values.enumerated().map { index, value in
            HourlyWeather(
                date: calendar.date(byAdding: .hour, value: index, to: start) ?? start,
                temperatureFahrenheit: value.0,
                dewPointFahrenheit: value.1,
                precipitationChance: value.2,
                isPrecipitating: false,
                isThunderstorm: false,
                windMPH: value.3,
                gustMPH: value.3 + 4,
                symbolName: value.4
            )
        }
        return WeatherSnapshot(
            locationName: "Wilmington, DE",
            coordinate: .init(latitude: 39.7391, longitude: -75.5398),
            fetchedAt: .now,
            current: hourly[0],
            hourly: hourly
        )
    }
}
