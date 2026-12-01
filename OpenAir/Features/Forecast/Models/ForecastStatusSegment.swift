import Foundation

struct ForecastStatusSegment: Identifiable, Equatable {
    let start: Date
    let end: Date
    let status: RecommendationStatus

    var id: Date { start }

    static func segments(for items: [ForecastTimelineItem]) -> [ForecastStatusSegment] {
        var segments: [ForecastStatusSegment] = []
        for (index, item) in items.enumerated() {
            let hourEnd = item.date.addingTimeInterval(3600)
            let end = index + 1 < items.count ? min(hourEnd, items[index + 1].date) : hourEnd
            guard end > item.date else { continue }

            if let previous = segments.last, previous.end == item.date, previous.status == item.status {
                segments[segments.count - 1] = .init(start: previous.start, end: end, status: item.status)
            } else {
                segments.append(.init(start: item.date, end: end, status: item.status))
            }
        }
        return segments
    }
}
