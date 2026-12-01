import Charts
import SwiftUI

struct ForecastAxisMetrics {
    let labelWidth: CGFloat
    private let spacing: CGFloat = 5

    var leadingInset: CGFloat { labelWidth + spacing }
}

struct ForecastPlotView: View {
    let plot: ForecastPlot
    let range: ForecastRange
    let selectedItem: ForecastTimelineItem?
    @Binding var selectedDate: Date?
    let dailyTotalText: String?
    let xDomain: ClosedRange<Date>
    let axes: ForecastAxisMetrics

    @ScaledMetric(relativeTo: .caption2) private var axisPadding = 9
    @ScaledMetric(relativeTo: .caption2) private var plotHeight = 120
    @ScaledMetric(relativeTo: .caption2) private var amountRowHeight = 64

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !plot.series.isEmpty {
                chartHeader(rangeTotal: nil) {
                    legend
                }
                HStack(spacing: 0) {
                    axisLabels(ticks: plot.ticks, domain: plot.yDomain, format: plot.label(for:))
                    chart
                }
                .frame(height: plotHeight)
            }

            if plot.showsAmounts {
                hourlyAmountRow
                    .padding(.top, plot.showsChance ? 6 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plot.kind.title)
        .accessibilityValue(selectedValues)
    }

    private var selectedValues: String {
        guard selectedItem != nil else { return "" }
        var values = plot.series.map { series in
            let value = selectedReading(for: series.metric) ?? String(localized: "Unavailable")
            return "\(series.title), \(value)"
        }
        if plot.showsAmounts {
            let value = selectedAmount.map { plot.precipitationUnit.formatted(inches: $0.inches) }
                ?? String(localized: "Unavailable")
            values.append(String(localized: "Hourly amount, \(value)"))
        }
        if let dailyTotalText {
            values.append(dailyTotalText)
        }
        if let rangeTotalText {
            values.append(rangeTotalText)
        }
        return values.joined(separator: ", ")
    }

    private var rangeTotalText: String? {
        guard let inches = plot.rangePrecipitationTotalInches else { return nil }
        let amount = plot.precipitationUnit.formatted(inches: inches)
        return range.precipitationTotalLabel(amount)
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

    private var selectedAmount: ForecastPrecipitationInterval? {
        guard let selectedItem else { return nil }
        return plot.hourlyAmounts.first { $0.contains(selectedItem.date) }
    }

    private func selectedReading(for metric: ForecastMetric) -> String? {
        selectedItem.flatMap { metric.formattedValue(for: $0, precipitationUnit: plot.precipitationUnit) }
    }

    @ViewBuilder
    private var legend: some View {
        let sizingValues = [plot.yDomain.lowerBound, plot.yDomain.upperBound].map(plot.label(for:))
        ForEach(plot.series) { series in
            let title = switch series.metric {
            case .wind: String(localized: "Wind")
            case .gust: String(localized: "Gusts")
            default: series.title
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 2))
                    path.addLine(to: CGPoint(x: 15, y: 2))
                }
                .stroke(series.metric.color, style: series.metric.lineStyle)
                .frame(width: 15, height: 4)
                readingLabel(title, value: selectedReading(for: series.metric), sizingValues: sizingValues)
            }
            .font(.caption.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readingLabel(_ title: String, value: String?, sizingValues: [String]) -> some View {
        ZStack(alignment: .topLeading) {
            // Keep the legend at the same height when values gain digits or become unavailable.
            Text("\(title): —")
                .hidden()
                .accessibilityHidden(true)
            ForEach(sizingValues.indices, id: \.self) { index in
                Text("\(title): \(sizingValues[index])")
                    .hidden()
                    .accessibilityHidden(true)
            }
            Text("\(title): \(value ?? "—")")
        }
        .monospacedDigit()
    }

    private var chart: some View {
        timelineChart(yDomain: plot.yDomain) {
            gridLines(at: plot.ticks)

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

    private var hourlyAmountRow: some View {
        let amount = selectedAmount.map { plot.precipitationUnit.formatted(inches: $0.inches) }
        let maximum = plot.amountScaleMaximum
        let domain = 0...maximum
        let ticks = [0, maximum]
        let color = ForecastMetric.precipitationAmount.color

        return VStack(alignment: .leading, spacing: 4) {
            chartHeader(rangeTotal: rangeTotalText) {
                readingLabel(
                    String(localized: "Amount"),
                    value: amount,
                    sizingValues: plot.amountValues.map(plot.precipitationUnit.formatted(inches:))
                )
            }

            if plot.hasAccumulation {
                HStack(spacing: 0) {
                    axisLabels(ticks: ticks, domain: domain, format: plot.precipitationUnit.axisLabel)
                    timelineChart(yDomain: domain, selectsHourlyAmounts: true) {
                        gridLines(at: ticks)
                        ForEach(plot.amountPoints) { point in
                            let time = PlottableValue.value("Time", point.date)
                            let depth = PlottableValue.value(ForecastMetric.precipitationAmountTitle, point.value)
                            let series = PlottableValue.value("Series", point.seriesID)
                            AreaMark(
                                x: time,
                                yStart: .value("Zero", 0.0),
                                yEnd: depth,
                                series: series
                            )
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(color.opacity(0.35))
                            LineMark(x: time, y: depth, series: series)
                                .interpolationMethod(.stepEnd)
                                .foregroundStyle(color)
                                .lineStyle(.init(lineWidth: 1.5))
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
        selectsHourlyAmounts: Bool = false,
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
                            if selectsHourlyAmounts, let hour = plot.hourlyAmounts.first(where: { $0.contains(date) }) {
                                selectedDate = hour.start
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
