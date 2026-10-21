import Foundation

nonisolated enum MerchantSuggestions {
    struct Suggestion: Equatable {
        let word: String
        let options: [String]
    }

    static func find(in text: String, merchants: [String]) -> Suggestion? {
        let known = Array(Set(merchants.filter { $0.count >= 3 }))
        guard !known.isEmpty else { return nil }
        let words = text.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)

        for word in words where word.count >= 3 {
            let latin = transliterate(word.lowercased())
            let scored = known
                .map { (name: $0, distance: distance(latin, $0.lowercased())) }
                .filter { $0.distance <= max(1, $0.name.count / 3) && $0.name != word }
                .sorted { $0.distance < $1.distance }
            if !scored.isEmpty {
                return Suggestion(word: word, options: scored.prefix(2).map(\.name))
            }
        }
        return nil
    }

    static func replace(_ word: String, with merchant: String, in text: String) -> String {
        guard let range = text.range(of: word, options: .caseInsensitive) else { return text }
        return text.replacingCharacters(in: range, with: merchant)
    }

    private static let table: [Character: String] = [
        "а": "a", "б": "b", "в": "v", "г": "h", "ґ": "g", "д": "d", "е": "e", "є": "ie", "ж": "zh",
        "з": "z", "и": "y", "і": "i", "ї": "i", "й": "i", "к": "k", "л": "l", "м": "m", "н": "n",
        "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts",
        "ч": "ch", "ш": "sh", "щ": "shch", "ь": "", "ю": "iu", "я": "ia", "'": "", "’": "",
    ]

    static func transliterate(_ word: String) -> String {
        word.map { table[$0] ?? String($0) }.joined()
    }

    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            previous = current
        }
        return previous[b.count]
    }
}
