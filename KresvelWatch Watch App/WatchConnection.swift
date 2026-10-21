import Foundation
import Observation
import Security
import WatchConnectivity

@Observable
final class WatchConnection: NSObject, WCSessionDelegate {
    static let shared = WatchConnection()

    private(set) var serverURL: URL?
    private(set) var currency = "EUR"
    @ObservationIgnored private let defaults = UserDefaults.standard

    var token: String { WatchKeychain.read() ?? "" }
    var isConfigured: Bool { serverURL != nil && !token.isEmpty }

    override private init() {
        super.init()
        serverURL = defaults.string(forKey: "serverURL").flatMap(URL.init(string:))
        currency = defaults.string(forKey: "currency") ?? "EUR"
    }

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func apply(_ context: [String: String]) {
        guard let url = context["serverURL"], let token = context["token"] else { return }
        defaults.set(url, forKey: "serverURL")
        defaults.set(context["currency"] ?? "EUR", forKey: "currency")
        WatchKeychain.save(token)
        serverURL = URL(string: url)
        currency = context["currency"] ?? "EUR"
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext.compactMapValues { $0 as? String }
        guard !context.isEmpty else { return }
        Task { @MainActor in WatchConnection.shared.apply(context) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let context = applicationContext.compactMapValues { $0 as? String }
        Task { @MainActor in WatchConnection.shared.apply(context) }
    }
}

nonisolated enum WatchKeychain {
    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                               kSecAttrService as String: "KresvelWatch",
                                               kSecAttrAccount as String: "apiToken"]

    static func read() -> String? {
        var search = query
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ value: String) {
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var item = query
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }
}
