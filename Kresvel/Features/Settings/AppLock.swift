import LocalAuthentication
import SwiftUI

@Observable
final class AppLock {
    private(set) var isLocked: Bool
    private(set) var errorMessage: String?
    @ObservationIgnored private var isAuthenticating = false

    init() {
        isLocked = UserDefaults.standard.bool(forKey: SettingsKey.faceIDLock)
    }

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.faceIDLock) }

    func lockIfEnabled() {
        if Self.isEnabled { isLocked = true }
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if await Self.authenticate(reason: "Відкрити Kresvel") {
            isLocked = false
            errorMessage = nil
        } else {
            errorMessage = "Не вдалося підтвердити. Спробуй ще раз."
        }
    }

    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "код iPhone"
        }
    }
}

struct LockScreen: View {
    var errorMessage: String?
    var onUnlock: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            AgentAvatar(size: 72)
            Text("Kresvel").font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.ink)
            if let onUnlock {
                Button(action: onUnlock) {
                    Label("Відкрити через \(AppLock.biometryName)", systemImage: "faceid")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .frame(height: 52)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                if let errorMessage {
                    Text(errorMessage).font(.system(size: 14)).foregroundStyle(Theme.ink2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg.ignoresSafeArea())
    }
}
