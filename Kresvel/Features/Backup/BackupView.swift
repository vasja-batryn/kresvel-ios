import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    var onChanged: () -> Void = {}

    @State private var info: APIClient.BackupInfo?
    @State private var downloaded: URL?
    @State private var isSaving = false
    @State private var isPicking = false
    @State private var pendingRestore: URL?
    @State private var working = false
    @State private var message: String?
    @State private var errorMessage: String?
    @AppStorage("backupEncrypt") private var encrypt = true
    @State private var plainBackup: URL?
    @State private var password = ""
    @State private var passwordAgain = ""
    @State private var encryptedRestore: Data?
    @State private var restorePassword = ""
    private let api = APIClient()

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Автокопії на сервері").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
                    Text(autoText).font(.system(size: 14)).foregroundStyle(Theme.ink2)
                }
                .padding(.vertical, 4)
            }

            Section {
                Button {
                    Task { await download() }
                } label: {
                    Label("Зберегти копію в iCloud Drive / Файли", systemImage: "icloud.and.arrow.up")
                }
                .disabled(working)
                Toggle("Шифрувати паролем", isOn: $encrypt)
            } footer: {
                Text(encrypt
                     ? "Файл шифрується на iPhone (AES-GCM). Пароль ніде не зберігається: забудеш його — копію не відкрити ніхто, і ми теж."
                     : "Уся база одним файлом: витрати, чеки, бюджети, правила. Фото чеків не входять — вони лежать у папці receipts/ на сервері.")
            }

            Section {
                Button(role: .destructive) { isPicking = true } label: {
                    Label("Відновити з копії", systemImage: "arrow.counterclockwise")
                }
                .disabled(working)
            } footer: {
                Text("Поточні дані буде замінено. Перед заміною сервер збереже їх окремою копією.")
            }

            if let message {
                Section { Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accentText) }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay { if working { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Резервні копії")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await loadInfo() }
        .fileMover(isPresented: $isSaving, file: downloaded) { result in
            switch result {
            case .success: message = "Копію збережено"
            case .failure(let error): errorMessage = error.localizedDescription
            }
            downloaded = nil
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.data, .item]) { result in
            switch result {
            case .success(let url): pendingRestore = url
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
        .confirmationDialog("Замінити всі дані вмістом копії?", isPresented: Binding(
            get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                            titleVisibility: .visible, presenting: pendingRestore) { url in
            Button("Відновити з \(url.lastPathComponent)", role: .destructive) {
                Task { await restore(url) }
            }
        } message: { _ in
            Text("Витрати, бюджети й налаштування стануть такими, як у копії.")
        }
        .sheet(isPresented: Binding(get: { plainBackup != nil }, set: { if !$0 { discardPlain() } })) {
            passwordSheet.presentationDetents([.height(320)])
        }
        .alert("Пароль копії", isPresented: Binding(get: { encryptedRestore != nil },
                                                    set: { if !$0 { encryptedRestore = nil; restorePassword = "" } })) {
            SecureField("Пароль", text: $restorePassword)
            Button("Відновити", role: .destructive) { Task { await restoreEncrypted() } }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Ця копія зашифрована. Поточні дані буде замінено.")
        }
    }

    private var passwordSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Пароль для копії").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink)
            SecureField("Пароль (мінімум 8 символів)", text: $password).textContentType(.newPassword)
            SecureField("Ще раз", text: $passwordAgain).textContentType(.newPassword)
            if !passwordAgain.isEmpty && password != passwordAgain {
                Text("Паролі не збігаються").font(.system(size: 13)).foregroundStyle(Theme.redText)
            }
            Text("Збережи його в менеджері паролів: без нього копію не відновити.")
                .font(.system(size: 13)).foregroundStyle(Theme.ink2)
            Button {
                Task { await encryptAndSave() }
            } label: {
                Text("Зашифрувати й зберегти").font(.system(size: 17, weight: .semibold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(password.count < 8 || password != passwordAgain || working)
        }
        .padding(20)
        .textFieldStyle(.roundedBorder)
    }

    private var autoText: String {
        guard let info else { return "Перевіряю…" }
        guard let last = info.last else { return "Ще не було — перша з'явиться протягом години після запуску сервера." }
        return "Остання: \(last). Зберігаються \(info.count) з \(info.keep) останніх днів."
    }

    private func loadInfo() async {
        info = try? await api.backupInfo()
    }

    private func download() async {
        working = true
        defer { working = false }
        message = nil
        errorMessage = nil
        do {
            let url = try await api.downloadBackup()
            if encrypt {
                plainBackup = url
            } else {
                downloaded = url
                isSaving = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func encryptAndSave() async {
        guard let plain = plainBackup else { return }
        working = true
        defer { working = false }
        let secret = password
        do {
            let encrypted = try await Task.detached {
                try BackupCrypto.encrypt(try Data(contentsOf: plain), password: secret)
            }.value
            let url = plain.deletingPathExtension().appendingPathExtension(BackupCrypto.fileExtension)
            try encrypted.write(to: url, options: .atomic)
            discardPlain()
            downloaded = url
            isSaving = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func discardPlain() {
        if let plainBackup { try? FileManager.default.removeItem(at: plainBackup) }
        plainBackup = nil
        password = ""
        passwordAgain = ""
    }

    private func restoreEncrypted() async {
        guard let file = encryptedRestore else { return }
        let secret = restorePassword
        encryptedRestore = nil
        restorePassword = ""
        working = true
        defer { working = false }
        do {
            let plain = try await Task.detached { try BackupCrypto.decrypt(file, password: secret) }.value
            try await upload(plain, filename: "kresvel-restored.db")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func upload(_ data: Data, filename: String) async throws {
        let result = try await api.restoreBackup(data, filename: filename)
        message = "Відновлено: \(result.expenses) \(Plural.records(result.expenses)). Попередні дані — у \(result.previousSavedAs)"
        onChanged()
        await loadInfo()
    }

    private func restore(_ url: URL) async {
        working = true
        defer { working = false }
        message = nil
        errorMessage = nil
        do {
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            if BackupCrypto.isEncrypted(data) {
                encryptedRestore = data
                return
            }
            try await upload(data, filename: url.lastPathComponent)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
