import SwiftUI

extension EnvironmentValues {
    @Entry var userPreferenceStore: UserPreferenceStoring = DefaultNoOpUserPreferenceStore()
}

// Default no-op implementation
final class DefaultNoOpUserPreferenceStore: UserPreferenceStoring {
    var hasCompletedOnboarding: Bool = false
    var savedPlace: SavedPlace? = nil
    var lastKnownCurrentLocation: SavedPlace? = nil
    var followLocationInBackground: Bool? = nil
    var hasRequestedAlwaysLocationAccess = false
    var backgroundFollowTipState: BackgroundFollowTipState = .uninitialized
    var recommendationStabilization: RecommendationStabilizationState? = nil
    var preferences: ComfortPreferences = .init()
    var forecastRange: ForecastRange = .tenDays
    var forecastReadings: Set<ForecastMetric>? = nil
    var reviewSignificantEventCount: Int = 0
    var lastReviewRequestAttemptAt: Date? = nil
}
