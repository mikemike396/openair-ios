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
    let selectDate: (Date) -> Void
    let dailyTotalText: String?
    let rangeTotalText: String?
    let xDomain: ClosedRange<Date>
    let axes: ForecastAxisMetrics

    @ScaledMetric(relativeTo: .caption2) private var defaultAxisPadding = 9
    @ScaledMetric(relativeTo: .caption2) private var plotHeight = 120
    @ScaledMetric(relativeTo: .caption2) private var amountRowHeight = 76

    private var axisPadding: CGFloat { defaultAxisPadding }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            chartHeader {
                legend
                if plot.showsAmounts {
                    amountLegend
                }
            }

            if plot.showsChart {
                HStack(spacing: 0) {
                    axisLabels(ticks: chartTicks, domain: plot.yDomain, format: plot.label(for:))
                    chart
                }
                .frame(height: plot.series.isEmpty ? amountRowHeight : plotHeight)
            }

            if plot.showsAmounts && !plot.hasAccumulation {
                precipitationAmountNote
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
            let value = selectedReading(for: .precipitationAmount) ?? String(localized: "Unavailable")
            if let kind = selectedItem?.weather.resolvedPrecipitationKind,
               (selectedItem?.weather.precipitationAmountInches ?? 0) > 0 || selectedItem?.weather.isPrecipitating == true
            {
                values.append(String(localized: "Hourly \(kind.label.lowercased()), \(value)"))
            } else {
                values.append(String(localized: "Hourly amount, \(value)"))
            }
        }
        if let dailyTotalText {
            values.append(dailyTotalText)
        }
        if let rangeTotalText {
            values.append(rangeTotalText)
        }
        return values.joined(separator: ", ")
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

    private func chartHeader<Labels: View>(@ViewBuilder labels: () -> Labels) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12, content: labels)
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 4, content: labels)
        }
        .font(.caption.weight(.semibold))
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
            case .precipitationChance: String(localized: "Chance")
            default: series.title
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if series.metric == .precipitationChance {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(series.metric.color.opacity(0.24))
                        .frame(width: 10, height: 8)
                } else {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 2))
                        path.addLine(to: CGPoint(x: 15, y: 2))
                    }
                    .stroke(series.metric.color, style: series.metric.lineStyle(itemCount: plot.itemCount))
                    .frame(width: 15, height: 4)
                }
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
            gridLines(at: chartTicks, opacity: plot.kind == .precipitation ? 0.12 : 0.17)

            ForEach(plot.series) { series in
                let metric = series.metric
                ForEach(series.references, id: \.self) { value in
                    RuleMark(y: .value("Preference limit", value))
                        .foregroundStyle(metric.color.opacity(0.30))
                        .lineStyle(.init(lineWidth: 1, dash: [4, 3]))
                }

                ForEach(series.points) { point in
                    if metric == .precipitationChance {
                        AreaMark(
                            x: .value("Time", point.date),
                            yStart: .value("Zero", 0.0),
                            yEnd: .value(series.title, point.value),
                            series: .value("Series", "\(metric.rawValue)-\(point.seriesID)")
                        )
                        .foregroundStyle(metric.color.opacity(0.24))
                        .interpolationMethod(.linear)
                    } else {
                        LineMark(
                            x: .value("Time", point.date),
                            y: .value(series.title, point.value),
                            series: .value("Series", "\(metric.rawValue)-\(point.seriesID)")
                        )
                        .foregroundStyle(metric.color)
                        .lineStyle(metric.lineStyle(itemCount: plot.itemCount))
                    }
                }
            }

            amountBars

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

    private var chartTicks: [Double] {
        plot.ticks
    }

    @ViewBuilder
    private var amountLegend: some View {
        let kinds = plot.presentPrecipitationKinds
        HStack(spacing: 10) {
            if kinds.isEmpty {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ForecastMetric.precipitationAmount.color)
                        .frame(width: 9, height: 9)
                    Text("Amount")
                }
            } else {
                ForEach(kinds, id: \.self) { kind in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(amountBarColor(for: kind, isSelected: false))
                            .frame(width: 9, height: 9)
                        Text(kind.label)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func amountBarColor(for kind: PrecipitationKind, isSelected: Bool) -> Color {
        let opacity = isSelected ? 1.0 : (plot.showsChance ? 0.72 : 0.85)
        return kind.color.opacity(opacity)
    }

    private var amountBars: some ChartContent {
        ForEach(plot.amountBars + plot.snowfallBars) { interval in
            let duration = interval.end.timeIntervalSince(interval.start)
            let offset = interval.isSnowfallDepth ? duration * 0.18 : -duration * 0.18
            let halfWidth = duration * 0.27
            let center = interval.start.addingTimeInterval(duration / 2 + offset)
            let barStart = max(xDomain.lowerBound, center.addingTimeInterval(-halfWidth))
            let barEnd = min(xDomain.upperBound, center.addingTimeInterval(halfWidth))
            let isSelected = selectedItem.map {
                $0.date >= interval.start && $0.date < interval.end
            } ?? false
            RectangleMark(
                xStart: .value("Bar start", barStart),
                xEnd: .value("Bar end", barEnd),
                yStart: .value("Zero", 0.0),
                yEnd: .value(ForecastMetric.precipitationAmountTitle, plot.amountPlotValue(inches: interval.inches))
            )
            .foregroundStyle(interval.isSnowfallDepth
                ? PrecipitationKind.snow.color
                : amountBarColor(for: interval.kind, isSelected: isSelected))
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
        }
    }

    private func gridLines(at ticks: [Double], opacity: Double) -> some ChartContent {
        ForEach(ticks, id: \.self) { tick in
            RuleMark(y: .value("Scale", tick))
                .foregroundStyle(.secondary.opacity(opacity))
        }
    }

    @ChartContentBuilder
    private var selectionRule: some ChartContent {
        if let selectedItem {
            RuleMark(
                x: .value("Selected time", selectedItem.date),
                yStart: .value("Minimum", plot.yDomain.lowerBound),
                yEnd: .value("Maximum", plot.yDomain.upperBound)
            )
                .foregroundStyle(Color.primary.opacity(0.55))
                .lineStyle(.init(lineWidth: 1.2))
        }
    }

    private func timelineChart<Content: ChartContent>(
        yDomain: ClosedRange<Double>,
        @ChartContentBuilder content: () -> Content
    ) -> some View {
        Chart(content: content)
            .chartXScale(domain: xDomain, range: .plotDimension(padding: 0))
            .chartYScale(domain: yDomain, range: .plotDimension(padding: axisPadding))
            .chartPlotStyle { plot in plot.clipped() }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartOverlay { chart in
                GeometryReader { geometry in
                    if let plotFrame = chart.plotFrame {
                        let frame = geometry[plotFrame]
                        ForecastTimelineScrubber { x, _ in
                            guard let date = chart.value(atX: x, as: Date.self) else { return }
                            selectDate(date)
                        }
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)

                        if plot.showsSecondaryAmountScale {
                            VStack(alignment: .trailing, spacing: 0) {
                                amountScaleEndpoint(plot.amountScaleMaximum)
                                Spacer(minLength: 0)
                                amountScaleEndpoint(0)
                                    .offset(y: 4)
                            }
                            .frame(width: frame.width - 6, height: frame.height - 2, alignment: .trailing)
                            .position(x: frame.midX - 3, y: frame.midY)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
                }
            }
    }

    private func amountScaleEndpoint(_ value: Double) -> some View {
        Text(plot.precipitationUnit.axisLabel(value))
            .font(.caption2.monospacedDigit())
            .foregroundStyle(amountScaleColor)
            .padding(.horizontal, 3)
            .background(.regularMaterial, in: Capsule())
    }

    private var amountScaleColor: Color {
        plot.presentPrecipitationKinds.count == 1
            ? plot.presentPrecipitationKinds[0].color
            : ForecastMetric.precipitationAmount.color
    }

    private func axisLabels(
        ticks: [Double],
        domain: ClosedRange<Double>,
        format: @escaping (Double) -> String
    ) -> some View {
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
