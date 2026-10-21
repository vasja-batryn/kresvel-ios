import ActivityKit
import Foundation

nonisolated struct TripActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var totalBase: Decimal
        var baseCurrency: String
        var totalLocal: Decimal
        var localCurrency: String
        var dayNumber: Int
        var days: Int
        var perDayBase: Decimal
        var count: Int
        var hidden: Bool
    }

    var tripId: Int
    var title: String
}

enum TripActivityController {
    static func sync(_ trip: TripDTO?) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let running = Activity<TripActivityAttributes>.activities
        guard let trip, trip.isActive else {
            for activity in running { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let state = TripActivityAttributes.ContentState(
            totalBase: trip.totalBase, baseCurrency: trip.baseCurrency, totalLocal: trip.totalLocal,
            localCurrency: trip.currency, dayNumber: trip.dayNumber ?? 1, days: trip.days,
            perDayBase: trip.perDayBase, count: trip.count,
            hidden: UserDefaults.standard.bool(forKey: SettingsKey.hideAmounts))
        let stale = Calendar.current.startOfDay(for: .now).addingTimeInterval(24 * 3600)
        let content = ActivityContent(state: state, staleDate: stale)
        if let current = running.first(where: { $0.attributes.tripId == trip.id }) {
            await current.update(content)
            return
        }
        for activity in running { await activity.end(nil, dismissalPolicy: .immediate) }
        _ = try? Activity.request(attributes: TripActivityAttributes(tripId: trip.id, title: trip.title), content: content)
    }
}
