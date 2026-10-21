import SwiftUI
import UserNotifications

enum SettingsKey {
    static let userName = "userName"
    static let theme = "theme"
    static let eveningCheckIn = "eveningCheckIn"
    static let monthlyReview = "monthlyReview"
    static let lastGoodServerURL = "lastGoodServerURL"
    static let onboardingDone = "onboardingDone"
    static let faceIDLock = "faceIDLock"
    static let role = "serverRole"
    static let hideAmounts = "hideAmounts"
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "Як у системі"
        case .light:  "Світла"
        case .dark:   "Темна"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light:  .light
        case .dark:   .dark
        }
    }
}

enum EveningCheckIn {
    private static let id = "evening-check-in"

    static func enable() async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }

        let content = UNMutableNotificationContent()
        content.title = "Як минув день?"
        content.body = "Напиши агенту, що купив сьогодні, і він усе запише."
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 21), repeats: true)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func disable() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
