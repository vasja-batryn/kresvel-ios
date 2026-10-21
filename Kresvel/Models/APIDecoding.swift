import Foundation

extension JSONDecoder {
    nonisolated static func kresvel() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = APIDates.parse(text) { return date }
            throw DecodingError.dataCorruptedError(in: container,
                                                   debugDescription: "Невідомий формат дати: \(text)")
        }
        return decoder
    }
}

nonisolated enum APIDates {
    static func day(_ date: Date) -> String {
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = .current
        return day.string(from: date)
    }

    static func parse(_ text: String) -> Date? {
        if text.count == 10 {
            let day = DateFormatter()
            day.dateFormat = "yyyy-MM-dd"
            day.locale = Locale(identifier: "en_US_POSIX")
            day.timeZone = .current
            return day.date(from: text)
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: text) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: text) { return date }
        let trimmed = text.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return trimmed == text ? nil : iso.date(from: trimmed)
    }
}
