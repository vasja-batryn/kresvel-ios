import SwiftUI
import Observation

@Observable
final class ServerSettingsModel {
    enum Check: Equatable {
        case idle, checking, ok
        case failed(String)
    }

    var address: String
    var token: String
    private(set) var check: Check = .idle
    private(set) var saved: String
    private(set) var savedToken: String
    private(set) var lastGood: String?

    init() {
        let defaults = UserDefaults.standard
        let current = defaults.string(forKey: APIClient.serverURLKey) ?? APIClient.defaultServerURL
        saved = current
        address = current
        lastGood = defaults.string(forKey: SettingsKey.lastGoodServerURL)
        let currentToken = Keychain.read(Keychain.apiTokenAccount) ?? ""
        savedToken = currentToken
        token = currentToken
    }

    private var cleanToken: String { token.trimmingCharacters(in: .whitespacesAndNewlines) }

    var url: URL? {
        var text = address.trimmingCharacters(in: .whitespaces)
        while text.hasSuffix("/") { text.removeLast() }
        if !text.contains("://") { text = "http://" + text }
        guard let url = URL(string: text), let scheme = url.scheme, ["http", "https"].contains(scheme),
              let host = url.host(), !host.isEmpty else { return nil }
        return url
    }

    func addressChanged() {
        if check != .checking { check = .idle }
    }

    var canSave: Bool { check == .ok && (url?.absoluteString != saved || cleanToken != savedToken) }
    var showsLastGood: Bool { lastGood != nil && lastGood != url?.absoluteString }

    func test() async {
        if let code = ConnectCode.parse(cleanToken) {
            address = code.url
            token = code.token
        }
        guard let url else {
            check = .failed("Це не схоже на адресу. Приклад: http://192.168.1.40:8000")
            return
        }
        check = .checking
        switch await APIClient(baseURL: url, token: cleanToken).checkConnection(timeout: 10) {
        case .ok:
            check = .ok
            UserDefaults.standard.set(url.absoluteString, forKey: SettingsKey.lastGoodServerURL)
        case .unauthorized:
            check = .failed(cleanToken.isEmpty
                ? "Сервер просить токен. Встав значення API_TOKEN з файлу .env."
                : "Сервер працює, але токен не підходить. Скопіюй API_TOKEN з .env ще раз.")
        case .offline:
            check = .failed("Перевір адресу і чи працює сервер. Таймаут 10 с.")
        }
    }

    func save() {
        guard let url else { return }
        UserDefaults.standard.set(url.absoluteString, forKey: APIClient.serverURLKey)
        Keychain.save(cleanToken, for: Keychain.apiTokenAccount)
        savedToken = cleanToken
        saved = url.absoluteString
        address = saved
        check = .ok
        Task { await PartnerRole.refresh() }
        WatchSync.shared.push()
    }

    func apply(scanned text: String) async {
        guard let code = ConnectCode.parse(text) else {
            check = .failed("Це не QR підключення Kresvel.")
            return
        }
        address = code.url
        token = code.token
        await test()
    }

    func restoreLastGood() async {
        guard let lastGood else { return }
        address = lastGood
        await test()
    }
}

struct ServerSettingsView: View {
    @State private var model = ServerSettingsModel()
    @State private var isScanning = false
    var onSaved: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("АДРЕСА")
                TextField("http://127.0.0.1:8000", text: $model.address)
                    .font(.system(size: 16, design: .monospaced))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit { Task { await model.test() } }
                    .onChange(of: model.address) { model.addressChanged() }
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(borderColor, lineWidth: 1.5)
                    }

                sectionTitle("ТОКЕН ДОСТУПУ").padding(.top, 10)
                SecureField("API_TOKEN з .env сервера", text: $model.token)
                    .font(.system(size: 16, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.password)
                    .onChange(of: model.token) { model.addressChanged() }
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Text("Зберігається в Keychain, як паролі. Щоб не набирати руками, скопіюй на Mac — і встав на iPhone через спільний буфер обміну.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 4)

                Button { isScanning = true } label: {
                    Label("Сканувати QR підключення", systemImage: "qrcode.viewfinder")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.accentText)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 4)

                statusBanner

                Button { Task { await model.test() } } label: {
                    HStack(spacing: 6) {
                        if model.check == .checking {
                            ProgressView().tint(Theme.accentText)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text("Перевірити з'єднання")
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.accentText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(model.check == .checking)
                .padding(.top, 4)

                if model.showsLastGood, let lastGood = model.lastGood {
                    sectionTitle("ОСТАННЄ ВДАЛЕ").padding(.top, 14)
                    HStack(spacing: 10) {
                        Circle().fill(Theme.green).frame(width: 8, height: 8)
                        Text(lastGood)
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Spacer()
                        Button("Повернути") { Task { await model.restoreLastGood() } }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.accentText)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .card(radius: 16)
                }

                sectionTitle("ПІДКАЗКА").padding(.top, 14)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Симулятор: **http://127.0.0.1:8000**")
                    Text("Справжній iPhone: **http://<IP твого Mac>:8000**, а сервер запусти з `--host 0.0.0.0`. IP знайдеш у Параметрах Mac → Wi-Fi → Деталі.")
                }
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bg)
        .navigationTitle("Сервер")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            Button {
                model.save()
                onSaved()
                dismiss()
            } label: {
                Text("Зберегти")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(model.canSave ? .white : Theme.ink3)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(model.canSave ? Theme.accent : Theme.card2,
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!model.canSave)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .background(Theme.bg)
        }
        .animation(.snappy, value: model.check)
        .fullScreenCover(isPresented: $isScanning) {
            ZStack(alignment: .topTrailing) {
                BarcodeScanner { payload, _ in
                    isScanning = false
                    Task { await model.apply(scanned: payload) }
                }
                .ignoresSafeArea()
                Button { isScanning = false } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(.black.opacity(0.5), in: Circle())
                }
                .padding(20)
            }
        }
    }

    private var borderColor: Color {
        switch model.check {
        case .failed: Theme.red
        case .ok:     Theme.green
        default:      .clear
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        switch model.check {
        case .failed(let message):
            banner(symbol: "icloud.slash", tint: Theme.redText, background: Theme.redSoft,
                   title: "Не вдалося підключитись", text: message)
        case .ok:
            banner(symbol: "checkmark.icloud", tint: Theme.green, background: Theme.greenSoft,
                   title: "Підключено", text: model.canSave ? "Натисни «Зберегти», щоб перейти на цю адресу." : "Застосунок працює з цим сервером.")
        default:
            EmptyView()
        }
    }

    private func banner(symbol: String, tint: Color, background: Color, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 19))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                Text(text).font(.system(size: 13)).foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.ink2)
            .padding(.horizontal, 4)
    }
}

#Preview {
    NavigationStack { ServerSettingsView() }
}
