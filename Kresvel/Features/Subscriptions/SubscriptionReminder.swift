import Foundation
import UserNotifications

enum SubscriptionReminder {
    static let hour = 10
    private static let prefix = "subscription-"

    static func reschedule(_ subscriptions: [SubscriptionDTO], now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })

        guard !subscriptions.isEmpty,
              (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }

        let calendar = Calendar.current
        for subscription in subscriptions {
            guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: subscription.nextDate),
                  let fireDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dayBefore),
                  fireDate > now else { continue }

            let content = UNMutableNotificationContent()
            content.title = "Завтра спишеться \(subscription.title)"
            content.body = "\(Money.format(subscription.amount, subscription.currency)). Не користуєшся — саме час скасувати."
            content.sound = .default

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let request = UNNotificationRequest(identifier: prefix + subscription.key, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            try? await center.add(request)
        }
    }
}
