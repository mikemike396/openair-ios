import SwiftUI

struct ForecastDayAxisView: View {
    let xDomain: ClosedRange<Date>
    let calendar: Calendar
    let axes: ForecastAxisMetrics

    @ScaledMetric(relativeTo: .caption2) private var labelWidth = 44
    @ScaledMetric(relativeTo: .caption2) private var labelHeight = 20
    @Environment(\.locale) private var locale

    var body: some View {
        GeometryReader { proxy in
            let labels = ForecastDayAxisLabel.labels(
                for: xDomain,
                width: proxy.size.width,
                calendar: calendar,
                locale: locale,
                labelWidth: labelWidth,
                minimumSpacing: labelWidth + 8
            )
            ForEach(labels) { label in
                Text(label.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: labelWidth)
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
