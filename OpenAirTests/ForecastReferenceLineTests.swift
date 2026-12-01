import Testing
@testable import OpenAir

@Suite
struct ForecastReferenceLineTests {
    @Test(arguments: [TemperatureEvaluationSource.actual, .feelsLike])
    func temperatureReferencesApplyToEitherPreset(source: TemperatureEvaluationSource) {
        var preferences = ComfortPreferences()
        preferences.idealMinimumFahrenheit = 54
        preferences.idealMaximumFahrenheit = 76
        preferences.temperatureEvaluationSource = source

        #expect(ForecastMetric.temperature.referenceValues(for: preferences, unit: .fahrenheit) == [54, 76])
    }

    @Test
    func dewPointReferenceUsesConfiguredMaximum() {
        var preferences = ComfortPreferences()
        preferences.maximumDewPointFahrenheit = 61

        #expect(ForecastMetric.dewPoint.referenceValues(for: preferences, unit: .fahrenheit) == [61])
    }

    @Test
    func referencesConvertToCelsius() {
        var preferences = ComfortPreferences()
        preferences.idealMinimumFahrenheit = 50
        preferences.idealMaximumFahrenheit = 68
        preferences.maximumDewPointFahrenheit = 59
        preferences.temperatureEvaluationSource = .actual

        #expect(ForecastMetric.temperature.referenceValues(for: preferences, unit: .celsius) == [10, 20])
        #expect(ForecastMetric.dewPoint.referenceValues(for: preferences, unit: .celsius) == [15])
    }

    @Test
    func defaultsIncludeTemperatureDewPointAndPrecipitation() {
        #expect(ForecastMetric.defaults == [.temperature, .dewPoint, .precipitationChance, .precipitationAmount])
    }
}
