import Foundation

struct ForecastTimelineItem: Identifiable {
    let weather: HourlyWeather
    let status: RecommendationStatus
    let reasons: [RecommendationReason]
    let unit: TemperatureUnit
    let temperatureSource: TemperatureEvaluationSource
    let isObservation: Bool

    var id: Date { weather.date }
    var date: Date { weather.date }
    var dewPoint: Double { unit.chartValue(weather.dewPointFahrenheit) }

    var statusText: String {
        if status == .keepClosed, let reason = reasons.first {
            return "\(status.shortTitle) · \(reason.label)"
        }
        return status.shortTitle
    }
}

extension Array where Element == ForecastTimelineItem {
    func nearest(to date: Date) -> ForecastTimelineItem? {
        self.min {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        }
    }
}

extension TemperatureUnit {
    func chartValue(_ fahrenheit: Double) -> Double {
        switch self {
        case .fahrenheit: fahrenheit
        case .celsius: (fahrenheit - 32) * 5 / 9
        }
    }
}
