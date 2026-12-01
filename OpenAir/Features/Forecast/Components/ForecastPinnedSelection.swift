import SwiftUI

nonisolated enum ForecastSelectionPreference: PreferenceKey {
    struct Readout {
        let bounds: Anchor<CGRect>
        let date: Date
        let status: RecommendationStatus
    }

    struct Value {
        var readout: Readout?
        var timeline: Anchor<CGRect>?
    }

    static var defaultValue: Value { Value() }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value.readout = next.readout ?? value.readout
        value.timeline = next.timeline ?? value.timeline
    }
}

struct ForecastPinnedSelection: View {
    let selection: ForecastSelectionPreference.Value

    @Environment(\.calendar) private var calendar

    var body: some View {
        GeometryReader { geometry in
            if let readout = selection.readout, let timeline = selection.timeline {
                let timelineFrame = geometry[timeline]
                if geometry[readout.bounds].maxY <= 0, timelineFrame.maxY > 0 {
                    summary(for: readout)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(width: timelineFrame.width, alignment: .leading)
                        .background(Color(uiColor: .systemGray5), in: .rect(cornerRadius: 12))
                        .padding(.top, 4)
                        .offset(x: timelineFrame.minX)
                        .visualEffect { content, proxy in
                            content.offset(y: min(0, timelineFrame.maxY - proxy.size.height))
                        }
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }

    private func summary(for readout: ForecastSelectionPreference.Readout) -> some View {
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).hour()
        let time = Text(readout.date.formatted(style))
        let status = Text(readout.status.shortTitle).foregroundStyle(readout.status.color)

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                time
                Text(verbatim: "·").accessibilityHidden(true)
                status
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 2) {
                time
                status
            }
        }
        .font(.caption.weight(.semibold))
        .accessibilityElement(children: .combine)
    }
}
