import SwiftUI

struct ForecastView: View {
    let snapshot: WeatherSnapshot
    let plan: RecommendationPlan
    let preferences: ComfortPreferences
    @Binding var forecastRange: ForecastRange
    var initialSelectedDate: Date? = nil

    @Environment(\.userPreferenceStore) private var preferenceStore
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showsOptions = false

    private var readings: Set<ForecastMetric> {
        preferenceStore.forecastReadings ?? ForecastMetric.defaults
    }

    var body: some View {
        let unit = preferences.temperatureUnit
        let precipitationUnit = ForecastPrecipitationUnit(locale: locale)
        let items = Array(plan.hourly.prefix(forecastRange.hourCount))

        ScrollView {
            VStack(spacing: 18) {
                ForecastTimelineCard(
                    snapshot: snapshot,
                    chartData: ForecastChartData(
                        items: items,
                        unit: unit,
                        preferences: preferences,
                        readings: readings,
                        precipitationUnit: precipitationUnit,
                        observationDate: snapshot.current.date
                    ),
                    precipitationUnit: precipitationUnit,
                    initialSelectedDate: initialSelectedDate,
                    rangeTitle: forecastRange.title
                )
                HourlyDetailsCard(
                    items: items,
                    unit: unit,
                    temperatureSource: preferences.temperatureEvaluationSource
                )
                WeatherAttributionView()
            }
            .padding()
        }
        .overlayPreferenceValue(ForecastSelectionPreference.self) { selection in
            ForecastPinnedSelection(selection: selection)
        }
        .navigationTitle("Forecast")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsOptions = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "slider.horizontal.3")
                        if !dynamicTypeSize.isAccessibilitySize {
                            Text(forecastRange.title)
                        }
                    }
                }
                .accessibilityLabel("Forecast options")
                .accessibilityValue(forecastRange.title)
                .popover(isPresented: $showsOptions, arrowEdge: .top) {
                    forecastOptions
                        .presentationCompactAdaptation(.popover)
                }
            }
        }
        .appBackground()
    }

    private var forecastOptions: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                optionsHeading("Forecast range")
                ForEach(ForecastRange.allCases) { range in
                    optionRow(range.title, isSelected: forecastRange == range) {
                        forecastRange = range
                        showsOptions = false
                    }
                }

                Divider().padding(.vertical, 8)

                optionsHeading("Chart readings")
                ForEach(ForecastMetric.allCases) { metric in
                    let title = metric.title(for: preferences.temperatureEvaluationSource)
                    optionRow(title, isSelected: readings.contains(metric)) {
                        var selection = readings
                        if selection.remove(metric) == nil {
                            selection.insert(metric)
                        }
                        preferenceStore.forecastReadings = selection
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(idealWidth: 300, idealHeight: 570)
    }

    private func optionsHeading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func optionRow(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
                Text(title)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
