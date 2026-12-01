import SwiftUI

struct ForecastStatusBandView: View {
    let segments: [ForecastStatusSegment]
    let xDomain: ClosedRange<Date>
    let calendar: Calendar
    let axes: ForecastAxisMetrics
    let selectedItem: ForecastTimelineItem?
    @Binding var selectedDate: Date?
    let adjustSelection: (AccessibilityAdjustmentDirection) -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.12))

                ForEach(segments) { segment in
                    let start = position(for: segment.start, width: proxy.size.width)
                    let end = position(for: segment.end, width: proxy.size.width)
                    Rectangle()
                        .fill(segment.status.color)
                        .frame(width: max(end - start, 0))
                        .offset(x: start)
                }

                ForEach(ForecastDayBoundary.boundaries(for: xDomain, width: proxy.size.width, calendar: calendar)) { boundary in
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 1, height: max(proxy.size.height - 5, 0))
                        .offset(x: boundary.position)
                }
            }
            .clipShape(.capsule)
            .overlay(alignment: .leading) {
                if let selectedItem {
                    Rectangle()
                        .fill(.primary)
                        .frame(width: 1.5)
                        .offset(x: position(for: selectedItem.date, width: proxy.size.width))
                }
            }
            .overlay {
                ForecastTimelineScrubber { x, width in
                    let duration = xDomain.upperBound.timeIntervalSince(xDomain.lowerBound)
                    selectedDate = xDomain.lowerBound.addingTimeInterval(duration * x / width)
                }
            }
        }
        .frame(height: 16)
        .padding(.leading, axes.leadingInset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Window recommendations")
        .accessibilityValue(selectionDescription)
        .accessibilityAdjustableAction(adjustSelection)
    }

    private var selectionDescription: String {
        guard let selectedItem else { return "" }
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).hour()
        return "\(selectedItem.date.formatted(style)), \(selectedItem.status.shortTitle)"
    }

    private func position(for date: Date, width: CGFloat) -> CGFloat {
        let duration = xDomain.upperBound.timeIntervalSince(xDomain.lowerBound)
        guard duration > 0 else { return 0 }
        let fraction = date.timeIntervalSince(xDomain.lowerBound) / duration
        return width * min(max(fraction, 0), 1)
    }
}
