import Foundation
import Testing
@testable import OpenAir

@Test
func weatherCacheLoadsLegacySnapshotWithoutApparentTemperature() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "WeatherCacheTests.\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: url) }

    let weather: [String: Any] = [
        "date": 1_800,
        "temperatureFahrenheit": 60,
        "dewPointFahrenheit": 50,
        "precipitationChance": 0.1,
        "isPrecipitating": false,
        "isThunderstorm": false,
        "windMPH": 12,
        "gustMPH": 18,
        "symbolName": "sun.max"
    ]
    let payload: [String: Any] = [
        "locationName": "Wilmington, DE",
        "coordinate": ["latitude": 39.7391, "longitude": -75.5398],
        "fetchedAt": 1_800,
        "current": weather,
        "hourly": [weather]
    ]
    try JSONSerialization.data(withJSONObject: payload).write(to: url)

    let snapshot = try #require(WeatherCache(url: url).load())

    #expect(snapshot.current.temperatureFahrenheit == 60)
    #expect(snapshot.current.apparentTemperatureFahrenheit == 60)
    #expect(snapshot.hourly[0].apparentTemperatureFahrenheit == 60)
    #expect(snapshot.hourly[0].precipitationAmountInches == nil)
    #expect(snapshot.dailyPrecipitationInches(for: snapshot.current.date) == nil)
}

@Test
func dailyPrecipitationUsesTheForecastLocationsCalendarDay() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "WeatherCacheTests.\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: url) }

    let formatter = ISO8601DateFormatter()
    let firstDay = try #require(formatter.date(from: "2026-03-08T08:00:00Z"))
    let lastHourOfFirstDay = try #require(formatter.date(from: "2026-03-09T06:30:00Z"))
    let nextDay = try #require(formatter.date(from: "2026-03-09T07:00:00Z"))
    let unavailableDay = try #require(formatter.date(from: "2026-03-10T07:00:00Z"))
    let base = WeatherSnapshot.preview
    let snapshot = WeatherSnapshot(
        locationName: "Los Angeles",
        coordinate: .init(latitude: 34.05, longitude: -118.24),
        fetchedAt: firstDay,
        current: base.current,
        hourly: base.hourly,
        timeZoneIdentifier: "America/Los_Angeles",
        dailyPrecipitation: [
            .init(date: firstDay, amountInches: 0.42),
            .init(date: nextDay, amountInches: 0)
        ]
    )
    let cache = WeatherCache(url: url)
    cache.save(snapshot)
    let restored = try #require(cache.load())

    #expect(restored == snapshot)
    #expect(restored.dailyPrecipitationInches(for: firstDay) == 0.42)
    #expect(restored.dailyPrecipitationInches(for: lastHourOfFirstDay) == 0.42)
    #expect(restored.dailyPrecipitationInches(for: nextDay) == 0)
    #expect(restored.dailyPrecipitationInches(for: unavailableDay) == nil)
}
