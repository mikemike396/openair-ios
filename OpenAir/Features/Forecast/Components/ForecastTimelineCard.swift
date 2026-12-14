import SwiftUI

struct ForecastTimelineCard: View {
    let snapshot: WeatherSnapshot
    let chartData: ForecastChartData
    let precipitationUnit: ForecastPrecipitationUnit
    let initialSelectedDate: Date?
    let range: ForecastRange

    @Environment(\.calendar) private var calendar

    var body: some View {
        let forecastCalendar = snapshot.forecastTimeZone.map { timeZone in
            var calendar = calendar
            calendar.timeZone = timeZone
            return calendar
        } ?? calendar
        let dailyTotals = chartData.metrics.contains(.precipitationAmount)
            ? DailyPrecipitationLabels(snapshot: snapshot, items: chartData.items, calendar: forecastCalendar, unit: precipitationUnit)
            : nil
        WeatherCard {
            Content(
                chartData: chartData,
                precipitationUnit: precipitationUnit,
                dailyTotals: dailyTotals,
                calendar: forecastCalendar,
                initialSelectedDate: initialSelectedDate,
                range: range
            )
        }
        .environment(\.calendar, forecastCalendar)
        .transformAnchorPreference(key: ForecastSelectionPreference.self, value: .bounds) { selection, bounds in
            selection.timeline = bounds
        }
    }
}

private struct Content: View {
    let chartData: ForecastChartData
    let precipitationUnit: ForecastPrecipitationUnit
    let dailyTotals: DailyPrecipitationLabels?
    let calendar: Calendar
    let range: ForecastRange
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var axisLabelWidth = 42
    @ScaledMetric(relativeTo: .caption2) private var statusLabelSize = 10
    @State private var selectedDate: Date?

    init(
        chartData: ForecastChartData,
        precipitationUnit: ForecastPrecipitationUnit,
        dailyTotals: DailyPrecipitationLabels?,
        calendar: Calendar,
        initialSelectedDate: Date?,
        range: ForecastRange
    ) {
        self.chartData = chartData
        self.precipitationUnit = precipitationUnit
        self.dailyTotals = dailyTotals
        self.calendar = calendar
        self.range = range
        _selectedDate = State(initialValue: chartData.nearestItem(to: initialSelectedDate ?? .now)?.date)
    }

    private var axes: ForecastAxisMetrics {
        ForecastAxisMetrics(labelWidth: min(axisLabelWidth, 70))
    }

    var body: some View {
        let selectedItem = chartData.nearestItem(to: selectedDate)
        let firstChartID = chartData.plots.first(where: \.showsChart)?.id

        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(range.title) outlook")
                    .font(.title3.bold())
                Text(dateRangeText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityAddTraits(.isHeader)

            if chartData.items.count > 1, let selectedItem {
                let dailyTotal = dailyTotals?.label(for: selectedItem.date)
                SelectionReadout(
                    item: selectedItem,
                    reasonTexts: chartData.selectionReasonTexts,
                    metrics: chartData.metrics,
                    precipitationUnit: precipitationUnit,
                    dailyTotal: dailyTotal
                )

                if firstChartID == nil {
                    windowRecommendations(for: selectedItem)
                }

                if chartData.plots.isEmpty {
                    Text("Choose chart readings in Forecast options.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ForEach(chartData.plots) { plot in
                    let isFirstChart = plot.id == firstChartID
                    let rangeTotal = plot.rangePrecipitationTotalInches.map {
                        let precipitation = range.precipitationTotalLabel(precipitationUnit.formatted(inches: $0))
                        guard let snow = plot.rangeSnowfallTotalInches else { return precipitation }
                        return "\(precipitation) · \(String(localized: "Snow")): \(precipitationUnit.formatted(inches: snow))"
                    }
                    VStack(alignment: .leading, spacing: isFirstChart ? 15 : 4) {
                        ForecastPlotView(
                            plot: plot,
                            selectedItem: selectedItem,
                            selectDate: selectHour,
                            dailyTotalText: plot.showsAmounts ? dailyTotal?.text : nil,
                            rangeTotalText: rangeTotal,
                            xDomain: chartData.xDomain,
                            axes: axes
                        )
                        .accessibilityAdjustableAction(adjustSelection)

                        if isFirstChart {
                            windowRecommendations(for: selectedItem)
                        } else if plot.showsChart {
                            ForecastDayAxisView(
                                xDomain: chartData.xDomain,
                                calendar: calendar,
                                axes: axes
                            )
                        }

                        if plot.showsAmounts {
                            precipitationTotals(
                                selectedItem: selectedItem,
                                dailyTotal: dailyTotal,
                                rangeTotal: rangeTotal
                            )
                                .accessibilityHidden(true)
                        }
                    }
                }
            } else {
                ContentUnavailableView(
                    "Forecast unavailable",
                    systemImage: "chart.xyaxis.line",
                    description: Text("Hourly weather is not available yet.")
                )
            }
        }
    }

    @ViewBuilder
    private func precipitationTotals(
        selectedItem: ForecastTimelineItem,
        dailyTotal: DailyPrecipitationLabel?,
        rangeTotal: String?
    ) -> some View {
        if let rangeTotal {
            VStack(alignment: .leading, spacing: 4) {
                precipitationSummaryLine(icon: "clock", text: selectedHourPrecipitationLabel(for: selectedItem))
                precipitationSummaryLine(icon: "calendar", content: { dailyTotal })
                precipitationSummaryLine(icon: "calendar.badge.clock", text: rangeTotal)
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        } else {
            dailyTotal
        }
    }

    private func precipitationSummaryLine<Content: View>(
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon)
                .font(.caption2)
                .frame(width: 14)
                .accessibilityHidden(true)
            content()
        }
    }

    private func precipitationSummaryLine(icon: String, text: String) -> some View {
        precipitationSummaryLine(icon: icon) { Text(text) }
    }

    private func selectedHourPrecipitationLabel(for item: ForecastTimelineItem) -> String {
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated)
            .hour()
        let hour = item.date.formatted(style)
        let amount = item.weather.precipitationAmountInches.map {
            precipitationUnit.formatted(inches: $0)
        } ?? String(localized: "Unavailable")
        let snowText = item.weather.snowfallAmountInches.flatMap { snow in
            snow > 0 ? String(localized: " · Snow: \(precipitationUnit.formatted(inches: snow))") : nil
        } ?? ""
        return String(localized: "\(hour) · Precip: \(amount)\(snowText)")
    }

    private func windowRecommendations(for selectedItem: ForecastTimelineItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if dynamicTypeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { statusLabels }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { statusLabels }
                }
            }

            ZStack(alignment: .leading) {
                if !dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) { statusLabels }
                        .lineLimit(1)
                        .padding(.trailing, 2)
                        .frame(width: axes.leadingInset, alignment: .leading)
                }

                ForecastStatusBandView(
                    segments: chartData.statusSegments,
                    xDomain: chartData.xDomain,
                    calendar: calendar,
                    axes: axes,
                    selectedItem: selectedItem,
                    selectDate: selectHour,
                    adjustSelection: adjustSelection
                )
            }
            dayAxis
        }
    }

    private var dayAxis: some View {
        ForecastDayAxisView(
            xDomain: chartData.xDomain,
            calendar: calendar,
            axes: axes
        )
    }

    private var dateRangeText: String {
        guard let first = chartData.items.first?.date, let last = chartData.items.last?.date else { return "" }
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()
        return "\(first.formatted(style)) – \(last.formatted(style))"
    }

    private func selectHour(at date: Date) {
        guard let hour = chartData.nearestItem(to: date)?.date, hour != selectedDate else { return }
        selectedDate = hour
    }

    private func adjustSelection(_ direction: AccessibilityAdjustmentDirection) {
        guard let item = chartData.nearestItem(to: selectedDate),
              let index = chartData.items.firstIndex(where: { $0.id == item.id }) else { return }
        let next: Int
        switch direction {
        case .increment: next = index + 1
        case .decrement: next = index - 1
        @unknown default: return
        }
        guard chartData.items.indices.contains(next) else { return }
        selectedDate = chartData.items[next].date
    }

    @ViewBuilder
    private var statusLabels: some View {
        statusLabel("Open", accessibilityTitle: "Open window", status: .open)
        statusLabel("Closed", accessibilityTitle: "Keep closed", status: .keepClosed)
    }

    private func statusLabel(
        _ title: LocalizedStringKey,
        accessibilityTitle: LocalizedStringKey,
        status: RecommendationStatus
    ) -> some View {
        HStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 2)
                .fill(status.color)
                .frame(width: 7, height: 6)
            Text(title)
                .font(.system(size: statusLabelSize, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityLabel(accessibilityTitle)
        }
    }
}

private struct SelectionReadout: View {
    let item: ForecastTimelineItem
    let reasonTexts: [String]
    let metrics: [ForecastMetric]
    let precipitationUnit: ForecastPrecipitationUnit
    let dailyTotal: DailyPrecipitationLabel?

    @ScaledMetric(relativeTo: .caption2) private var metricWidth = 125

    var body: some View {
        SelectionReadoutLayout {
            readout
            reason(item.reasonText)
                .hidden()
                .accessibilityHidden(true)
            ZStack(alignment: .topLeading) {
                ForEach(reasonTexts, id: \.self) { reasonText in
                    reason(reasonText)
                }
            }
            .hidden()
            .accessibilityHidden(true)
            VStack(alignment: .leading) {
                dailyTotal
            }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .panel(cornerRadius: 12)
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                ForecastSelectionHeading(date: item.date, status: item.status)
                    .font(.subheadline.weight(.semibold))
                    .anchorPreference(key: ForecastSelectionPreference.self, value: .bounds) { bounds in
                        ForecastSelectionPreference.Value(heading: .init(
                            bounds: bounds,
                            date: item.date,
                            status: item.status
                        ))
                    }
                reason(item.reasonText)
            }

            if !metrics.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: metricWidth), alignment: .leading)], alignment: .leading, spacing: 6) {
                    ForEach(metrics) { metric in
                        let precipKind: PrecipitationKind? = if metric == .precipitationAmount,
                            (item.weather.precipitationAmountInches ?? 0) > 0 || item.weather.isPrecipitating
                        {
                            item.weather.resolvedPrecipitationKind
                        } else {
                            nil
                        }
                        let title = if let precipKind {
                            String(localized: "Hourly \(precipKind.label.lowercased())")
                        } else {
                            metric.shortTitle(for: item.temperatureSource)
                        }
                        let accessibilityTitle = if let precipKind {
                            String(localized: "Hourly \(precipKind.label.lowercased()) amount")
                        } else if metric == .precipitationAmount {
                            String(localized: "Hourly precipitation amount")
                        } else {
                            metric.title(for: item.temperatureSource)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel(accessibilityTitle)
                            if let value = metric.formattedValue(for: item, precipitationUnit: precipitationUnit) {
                                Text(value)
                                    .fontWeight(.semibold)
                            } else {
                                Text(verbatim: "—")
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel("Unavailable")
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.caption2)
            }
        }
    }

    private func reason(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct DailyPrecipitationLabels {
    private static let unavailable = String(localized: "Daily precip total unavailable")
    private let labelsByHour: [Date: String]
    private let possibleTexts: [String]

    init(snapshot: WeatherSnapshot, items: [ForecastTimelineItem], calendar: Calendar, unit: ForecastPrecipitationUnit) {
        guard let timeZone = snapshot.forecastTimeZone else {
            labelsByHour = [:]
            possibleTexts = [Self.unavailable]
            return
        }

        var forecastCalendar = calendar
        forecastCalendar.timeZone = timeZone
        let style = Date.FormatStyle(calendar: calendar, timeZone: timeZone).weekday(.abbreviated)
        let dayComponents: Set<Calendar.Component> = [.year, .month, .day]

        labelsByHour = items.reduce(into: [:]) { labels, item in
            let date = item.date
            guard let inches = snapshot.dailyPrecipitationInches(for: date) else {
                labels[date] = Self.unavailable
                return
            }
            let day = date.formatted(style)
            let amount = unit.formatted(inches: inches)
            let snowfall = snapshot.dailySnowfallInches(for: date).flatMap { $0 > 0 ? unit.formatted(inches: $0) : nil }
            let snowText = snowfall.map { " · \(String(localized: "Snow")): \($0)" } ?? ""
            if forecastCalendar.dateComponents(dayComponents, from: date) != calendar.dateComponents(dayComponents, from: date) {
                let zone = timeZone.abbreviation(for: date) ?? timeZone.identifier
                labels[date] = String(localized: "\(day) · Precip (\(zone)): \(amount)") + snowText
            } else {
                labels[date] = String(localized: "\(day) · Precip: \(amount)") + snowText
            }
        }
        possibleTexts = Set(labelsByHour.values).sorted()
    }

    func label(for date: Date) -> DailyPrecipitationLabel {
        DailyPrecipitationLabel(text: labelsByHour[date] ?? Self.unavailable, possibleTexts: possibleTexts)
    }
}

private struct DailyPrecipitationLabel: View {
    let text: String
    let possibleTexts: [String]

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Reserve the same height when a date or time zone label wraps.
            ForEach(possibleTexts, id: \.self) { candidate in
                Text(candidate)
                    .hidden()
                    .accessibilityHidden(true)
            }
            Text(text)
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SelectionReadoutLayout: Layout {
    private let footerSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let contentProposal = ProposedViewSize(width: width, height: nil)
        let readout = subviews[0].sizeThatFits(contentProposal)
        let reasonHeight = subviews[1].sizeThatFits(contentProposal).height
        let maximumReasonHeight = subviews[2].sizeThatFits(contentProposal).height
        let footer = subviews[3].sizeThatFits(contentProposal)
        let reservedHeight = max(0, maximumReasonHeight - reasonHeight)
        let footerHeight = footer.height > 0 ? footerSpacing + footer.height : 0
        return CGSize(width: width ?? max(readout.width, footer.width), height: readout.height + reservedHeight + footerHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let contentProposal = ProposedViewSize(width: bounds.width, height: nil)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: contentProposal)
        // Reserve any extra reason height above the footer without separating the header from its readings.
        subviews[3].place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: contentProposal)
    }
}
