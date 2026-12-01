import Charts
import SwiftUI

struct ForecastAxisMetrics {
    let labelWidth: CGFloat
    private let spacing: CGFloat = 5

    var leadingInset: CGFloat { labelWidth + spacing }
}

struct ForecastPlotView: View {
    let plot: ForecastPlot
    let selectedItem: ForecastTimelineItem?
    @Binding var selectedDate: Date?
    let xDomain: ClosedRange<Date>
    let axes: ForecastAxisMetrics

    @ScaledMetric(relativeTo: .caption2) private var axisPadding = 9
    @ScaledMetric(relativeTo: .caption2) private var plotHeight = 120
    @ScaledMetric(relativeTo: .caption2) private var amountRowHeight = 64

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            chartHeader(rangeTotal: plot.showsAmountBars ? rangeTotalText : nil) {
                legend
            }

            if plot.showsAmountBars {
                precipitationAmountNote
            }

            if plot.showsChart {
                HStack(spacing: 0) {
                    axisLabels(ticks: plot.ticks, domain: plot.yDomain, format: plot.label(for:))
                    chart
                }
                .frame(height: plotHeight)
            }

            if plot.showsChance && plot.showsAmounts {
                wetStretchAmountRow
                    .padding(.top, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plot.kind.title)
        .accessibilityValue(selectedValues)
    }

    private var selectedValues: String {
        guard let selectedItem else { return "" }
        var values = plot.series.map { series in
            let value = series.metric.formattedValue(for: selectedItem, precipitationUnit: plot.precipitationUnit)
                ?? String(localized: "Unavailable")
            return "\(series.title), \(value)"
        }
        if plot.showsAmounts {
            let amount = plot.hourlyAmounts.first { $0.contains(selectedItem.date) }
            let value = amount.map { plot.precipitationUnit.formatted(inches: $0.inches) }
                ?? String(localized: "Unavailable")
            values.append(String(localized: "Hourly amount, \(value)"))
        }
        if let stretch = selectedWetStretch {
            let value = plot.precipitationUnit.formatted(inches: stretch.inches)
            values.append(String(localized: "Precipitation total for this wet period, \(value)"))
        }
        if let rangeTotalText {
            values.append(rangeTotalText)
        }
        return values.joined(separator: ", ")
    }

    private var rangeTotalText: String? {
        guard let inches = plot.rangePrecipitationTotalInches else { return nil }
        let amount = plot.precipitationUnit.formatted(inches: inches)
        return String(localized: "Range total: \(amount)")
    }

    @ViewBuilder
    private var precipitationAmountNote: some View {
        Group {
            switch plot.rangePrecipitationTotalInches {
            case nil: Text("Amounts unavailable")
            case 0?: Text("No accumulation forecast")
            default: EmptyView()
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func chartHeader<Labels: View>(rangeTotal: String?, @ViewBuilder labels: () -> Labels) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                HStack(spacing: 12, content: labels)
                    .fixedSize(horizontal: true, vertical: false)
                if let rangeTotal {
                    Spacer(minLength: 0)
                    Text(rangeTotal)
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                labels()
                if let rangeTotal {
                    Text(rangeTotal)
                        .monospacedDigit()
                }
            }
        }
        .font(.caption.weight(.semibold))
    }

    private var selectedWetStretch: ForecastPrecipitationInterval? {
        guard let selectedItem else { return nil }
        return plot.wetStretches.first { $0.contains(selectedItem.date) }
    }

    @ViewBuilder
    private var legend: some View {
        if plot.showsAmountBars {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(ForecastMetric.precipitationAmount.color.opacity(0.65))
                    .frame(width: 11, height: 8)
                Text("Amount")
                    .font(.caption.weight(.semibold))
            }
        }
        ForEach(plot.series) { series in
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 2))
                    path.addLine(to: CGPoint(x: 15, y: 2))
                }
                .stroke(series.metric.color, style: series.metric.lineStyle)
                .frame(width: 15, height: 4)
                Text(series.title)
                    .font(.caption.weight(.semibold))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var chart: some View {
        timelineChart(yDomain: plot.yDomain) {
            gridLines(at: plot.ticks)

            if plot.showsAmountBars {
                ForEach(plot.hourlyAmounts.filter { $0.inches > 0 }) { bar in
                    amountBar(bar)
                }
            }

            ForEach(plot.series) { series in
                let metric = series.metric
                ForEach(series.references, id: \.self) { value in
                    RuleMark(y: .value("Preference limit", value))
                        .foregroundStyle(metric.color.opacity(0.72))
                        .lineStyle(.init(lineWidth: 1.25, dash: [4, 3]))
                }

                ForEach(series.points) { point in
                    LineMark(
                        x: .value("Time", point.date),
                        y: .value(series.title, point.value),
                        series: .value("Series", "\(metric.rawValue)-\(point.seriesID)")
                    )
                    .foregroundStyle(metric.color)
                    .lineStyle(metric.lineStyle)
                }
            }

            selectionRule

            if let selectedItem {
                ForEach(plot.series) { series in
                    if let point = series.points.first(where: { $0.date == selectedItem.date }) {
                        PointMark(
                            x: .value("Selected time", point.date),
                            y: .value(series.title, point.value)
                        )
                        .foregroundStyle(series.metric.color)
                        .symbolSize(42)
                    }
                }
            }
        }
    }

    private var wetStretchAmountRow: some View {
        let selectedStretchID = selectedWetStretch?.id
        let maximum = plot.wetStretchScaleMaximum
        let domain = 0...maximum
        let ticks = [0, maximum]

        return VStack(alignment: .leading, spacing: 4) {
            chartHeader(rangeTotal: rangeTotalText) {
                // Measure all headings so scrubbing cannot switch the header between one and two rows.
                ZStack(alignment: .topLeading) {
                    Text("Amount")
                        .opacity(selectedStretchID == nil ? 1 : 0)
                    ForEach(plot.wetStretches) { stretch in
                        let amount = plot.precipitationUnit.formatted(inches: stretch.inches)
                        Text("Amount · \(amount)")
                            .opacity(stretch.id == selectedStretchID ? 1 : 0)
                    }
                }
                .monospacedDigit()
            }

            if !plot.wetStretches.isEmpty {
                HStack(spacing: 0) {
                    axisLabels(ticks: ticks, domain: domain, format: plot.precipitationUnit.axisLabel)
                    timelineChart(yDomain: domain, selectsWetStretches: true) {
                        gridLines(at: ticks)
                        ForEach(plot.wetStretches) { stretch in
                            amountBar(stretch)
                            // Keep trace amounts visible even when their bar is less than a pixel high.
                            RuleMark(
                                xStart: .value("Start", stretch.start),
                                xEnd: .value("End", stretch.end),
                                y: .value("Zero", 0.0)
                            )
                            .foregroundStyle(ForecastMetric.precipitationAmount.color)
                            .lineStyle(.init(lineWidth: 1))
                        }
                        selectionRule
                    }
                }
                .frame(height: amountRowHeight)
            } else {
                precipitationAmountNote
            }
        }
    }

    private func amountBar(_ interval: ForecastPrecipitationInterval) -> some ChartContent {
        RectangleMark(
            xStart: .value("Start", max(interval.start, xDomain.lowerBound)),
            xEnd: .value("End", min(interval.end, xDomain.upperBound)),
            yStart: .value("Zero", 0.0),
            yEnd: .value(ForecastMetric.precipitationAmountTitle, plot.precipitationUnit.converted(fromInches: interval.inches))
        )
        .foregroundStyle(ForecastMetric.precipitationAmount.color.opacity(
            selectedItem.map { interval.contains($0.date) } == true ? 0.90 : 0.60
        ))
    }

    private func gridLines(at ticks: [Double]) -> some ChartContent {
        ForEach(ticks, id: \.self) { tick in
            RuleMark(y: .value("Scale", tick))
                .foregroundStyle(.secondary.opacity(0.17))
        }
    }

    @ChartContentBuilder
    private var selectionRule: some ChartContent {
        if let selectedItem {
            RuleMark(x: .value("Selected time", selectedItem.date))
                .foregroundStyle(Color.primary.opacity(0.55))
                .lineStyle(.init(lineWidth: 1.2))
        }
    }

    private func timelineChart<Content: ChartContent>(
        yDomain: ClosedRange<Double>,
        selectsWetStretches: Bool = false,
        @ChartContentBuilder content: () -> Content
    ) -> some View {
        Chart(content: content)
            .chartXScale(domain: xDomain, range: .plotDimension(padding: 0))
            .chartYScale(domain: yDomain, range: .plotDimension(padding: axisPadding))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartOverlay { chart in
                GeometryReader { geometry in
                    if let plotFrame = chart.plotFrame {
                        let frame = geometry[plotFrame]
                        ForecastTimelineScrubber { x, _ in
                            guard let date = chart.value(atX: x, as: Date.self) else { return }
                            if selectsWetStretches, let stretch = plot.wetStretches.first(where: { $0.contains(date) }) {
                                selectedDate = min(date, stretch.end.addingTimeInterval(-3600))
                            } else {
                                selectedDate = date
                            }
                        }
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
    }

    private func axisLabels(ticks: [Double], domain: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
        GeometryReader { proxy in
            ForEach(ticks, id: \.self) { tick in
                let fraction = (tick - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
                let y = proxy.size.height - axisPadding - fraction * (proxy.size.height - 2 * axisPadding)
                Text(format(tick))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(width: axes.labelWidth, alignment: .trailing)
                    .position(x: axes.labelWidth / 2, y: y)
            }
        }
        .frame(width: axes.leadingInset)
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}
