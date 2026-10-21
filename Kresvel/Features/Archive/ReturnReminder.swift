import Foundation
import UserNotifications

enum ReturnReminder {
    static let daysBefore = 3
    static let hour = 10

    private static func id(_ receiptId: Int) -> String { "return-\(receiptId)" }

    static func fireDate(for receipt: ReceiptDTO, now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard !receipt.returned, let deadline = receipt.returnDeadline(calendar: calendar),
              let preferredDay = calendar.date(byAdding: .day, value: -daysBefore, to: deadline),
              let preferred = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: preferredDay),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
              let tomorrowAt10 = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: tomorrow)
        else { return nil }
        let date = preferred > now ? preferred : tomorrowAt10
        let lastMoment = calendar.date(bySettingHour: 23, minute: 59, second: 0, of: deadline) ?? deadline
        return date <= lastMoment ? date : nil
    }

    @discardableResult
    static func schedule(for receipt: ReceiptDTO, itemTitle: String? = nil) async -> Bool {
        cancel(receiptId: receipt.id)
        guard let date = fireDate(for: receipt) else { return true }
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }

        let calendar = Calendar.current
        let left = receipt.returnDeadline().map {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: $0)).day ?? 0
        } ?? daysBefore

        let content = UNMutableNotificationContent()
        content.title = left == 0 ? "Сьогодні останній день повернення" : "До кінця повернення \(left) \(Plural.days(left))"
        let what = [itemTitle, receipt.merchant].compactMap { $0 }.joined(separator: " ")
        let price = receipt.total.map { ", " + Money.format($0, receipt.currency ?? "EUR") } ?? ""
        content.body = "\(what.isEmpty ? "Покупка" : what)\(price). Чек уже в застосунку."
        content.sound = .default

        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(identifier: id(receipt.id), content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
        return (try? await center.add(request)) != nil
    }

    static func cancel(receiptId: Int) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id(receiptId)])
    }

    static func reminderText(for receipt: ReceiptDTO) -> String? {
        guard let date = fireDate(for: receipt) else { return nil }
        let day = Calendar.current.isDateInTomorrow(date) ? "завтра" : ReportDates.dayMonth(date)
        return "Нагадаю \(day) о \(hour):00"
    }
}

extension Plural {
    static func days(_ n: Int) -> String {
        let mod10 = n % 10, mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "день" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "дні" }
        return "днів"
    }
}
