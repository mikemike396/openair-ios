import SwiftUI

struct ForecastDayAxisView: View {
    let xDomain: ClosedRange<Date>
    let calendar: Calendar
    let axes: ForecastAxisMetrics

    @ScaledMetric(relativeTo: .caption2) private var labelWidth = 44
    @ScaledMetric(relativeTo: .caption2) private var compactLabelWidth = 36
    @ScaledMetric(relativeTo: .caption2) private var labelHeight = 20
    @Environment(\.locale) private var locale

    var body: some View {
        GeometryReader { proxy in
            let width = xDomain.upperBound.timeIntervalSince(xDomain.lowerBound) <= 24 * 3600
                ? compactLabelWidth : labelWidth
            let labels = ForecastDayAxisLabel.labels(
                for: xDomain,
                width: proxy.size.width,
                calendar: calendar,
                locale: locale,
                labelWidth: width,
                minimumSpacing: width + 8
            )
            ForEach(labels) { label in
                Text(label.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: width)
                    .position(x: label.position, y: labelHeight / 2)
            }
        }
        .frame(height: labelHeight)
        .padding(.leading, axes.leadingInset)
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}
