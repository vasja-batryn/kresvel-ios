import ActivityKit
import SwiftUI
import WidgetKit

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

private func money(_ value: Decimal, _ currency: String, hidden: Bool) -> String {
    hidden ? "•••" : value.formatted(.currency(code: currency).precision(.fractionLength(0)).locale(Locale(identifier: "uk_UA")))
}

struct TripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            TripLockScreenView(title: context.attributes.title, state: context.state)
                .padding(16)
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.title, systemImage: "airplane").font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(money(s.totalBase, s.baseCurrency, hidden: s.hidden)).font(.headline).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text("день \(s.dayNumber) з \(s.days)")
                        Spacer()
                        Text("\(money(s.perDayBase, s.baseCurrency, hidden: s.hidden)) / день")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "airplane")
            } compactTrailing: {
                Text(money(s.totalBase, s.baseCurrency, hidden: s.hidden)).monospacedDigit()
            } minimal: {
                Image(systemName: "airplane")
            }
        }
    }
}

struct TripLockScreenView: View {
    let title: String
    let state: TripActivityAttributes.ContentState

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: "airplane").font(.headline).foregroundStyle(.white)
                Text("день \(state.dayNumber) з \(state.days) · покупок: \(state.count)")
                    .font(.caption).foregroundStyle(.white.opacity(0.75))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(money(state.totalBase, state.baseCurrency, hidden: state.hidden))
                    .font(.title2.bold()).monospacedDigit().foregroundStyle(.white)
                if state.localCurrency != state.baseCurrency {
                    Text(money(state.totalLocal, state.localCurrency, hidden: state.hidden))
                        .font(.caption).monospacedDigit().foregroundStyle(.white.opacity(0.75))
                }
            }
        }
    }
}
