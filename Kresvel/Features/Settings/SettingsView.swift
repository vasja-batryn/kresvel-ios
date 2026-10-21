import SwiftUI

struct SettingsView: View {
    var onServerChanged: () -> Void = {}

    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.theme) private var theme: AppTheme = .system
    @AppStorage(SettingsKey.eveningCheckIn) private var isCheckInOn = false
    @AppStorage(SettingsKey.monthlyReview) private var isReviewReminderOn = false
    @AppStorage(SettingsKey.faceIDLock) private var isLockOn = false
    @AppStorage(SettingsKey.hideAmounts) private var hideAmounts = false

    @State private var serverStatus: ServerStatus = .checking
    @State private var isExportOpen = false
    @State private var isBaseCurrencyOpen = false
    @State private var baseCurrency = BaseCurrency.code
    @State private var isNotificationsDenied = false

    private enum ServerStatus { case checking, connected, unauthorized, offline }

    var body: some View {
        List {
            Section {
                SettingsRow(symbol: "person.fill", color: Color(hex: 0x2F5BFF), title: "Ім'я") {
                    TextField("Як до тебе звертатись", text: $userName)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(Theme.ink2)
                        .submitLabel(.done)
                }
            }
            .listRowBackground(Theme.card)

            Section {
                Button { isBaseCurrencyOpen = true } label: {
                    SettingsRow(symbol: "banknote.fill", color: Color(hex: 0x2F5BFF), title: "Основна валюта") {
                        HStack(spacing: 6) {
                            Text(baseCurrency).foregroundStyle(Theme.ink2)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.ink3)
                        }
                    }
                }
                .buttonStyle(.plain)
                NavigationLink {
                    CategoriesView(onChanged: onServerChanged)
                } label: {
                    SettingsRow(symbol: "square.grid.2x2.fill", color: Color(hex: 0xE8590C), title: "Категорії") {
                        Text("\(ExpenseCategory.allCases.count)").foregroundStyle(Theme.ink2)
                    }
                }
                NavigationLink {
                    BackupView(onChanged: onServerChanged)
                } label: {
                    SettingsRow(symbol: "externaldrive.fill.badge.checkmark", color: Color(hex: 0x2B8A3E), title: "Резервні копії") { EmptyView() }
                }
                NavigationLink {
                    ImportView(onChanged: onServerChanged)
                } label: {
                    SettingsRow(symbol: "doc.text.fill", color: Color(hex: 0x495057), title: "Імпорт виписки") { EmptyView() }
                }
                NavigationLink {
                    RulesView()
                } label: {
                    SettingsRow(symbol: "checklist", color: Color(hex: 0x7048E8), title: "Мої правила",
                                subtitle: "побажання до агента") { EmptyView() }
                }
            }
            .listRowBackground(Theme.card)

            Section {
                NavigationLink {
                    ServerSettingsView(onSaved: {
                        onServerChanged()
                        Task { await refreshServerStatus() }
                    })
                } label: {
                    SettingsRow(symbol: "server.rack", color: Color(hex: 0x0CA678), title: "Адреса сервера",
                                subtitle: serverSubtitle, subtitleDot: serverDotColor) { EmptyView() }
                }
                NavigationLink {
                    ReceiptsArchiveView(api: APIClient())
                } label: {
                    SettingsRow(symbol: "archivebox.fill", color: Color(hex: 0xF08C00), title: "Архів чеків",
                                subtitle: "Фото і PDF, терміни повернення") { EmptyView() }
                }
                Button { isExportOpen = true } label: {
                    SettingsRow(symbol: "square.and.arrow.up", color: Color(hex: 0x1C7ED6), title: "Експорт даних") {
                        HStack(spacing: 6) {
                            Text("CSV").foregroundStyle(Theme.ink2)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.ink3)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .listRowBackground(Theme.card)

            Section {
                SettingsRow(symbol: "circle.lefthalf.filled", color: Color(hex: 0x495057), title: "Тема") {
                    Picker("Тема", selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(Theme.ink2)
                }
                SettingsRow(symbol: "faceid", color: Color(hex: 0x0B7285), title: "Face ID і приватність",
                            subtitle: isLockOn ? "замок при виході з застосунку" : nil) {
                    Toggle("Face ID і приватність", isOn: Binding(get: { isLockOn }, set: { newValue in
                        Task {
                            let reason = newValue ? "Увімкнути замок Kresvel" : "Вимкнути замок Kresvel"
                            if await AppLock.authenticate(reason: reason) { isLockOn = newValue }
                        }
                    }))
                    .labelsHidden()
                    .tint(Theme.green)
                }
                SettingsRow(symbol: "eye.slash.fill", color: Color(hex: 0x5F3DC4), title: "Приховати суми",
                            subtitle: hideAmounts ? "усюди ••• замість цифр" : nil) {
                    Toggle("Приховати суми", isOn: $hideAmounts)
                        .labelsHidden()
                        .tint(Theme.green)
                }
                SettingsRow(symbol: "bell.fill", color: Color(hex: 0xD6336C), title: "Вечірній чек-ін",
                            subtitle: isCheckInOn ? "щодня о 21:00" : nil) {
                    Toggle("Вечірній чек-ін", isOn: $isCheckInOn)
                        .labelsHidden()
                        .tint(Theme.green)
                }
                SettingsRow(symbol: "sparkles", color: Color(hex: 0x7048E8), title: "Огляд місяця",
                            subtitle: isReviewReminderOn ? "1-го числа о 10:00" : nil) {
                    Toggle("Огляд місяця", isOn: $isReviewReminderOn)
                        .labelsHidden()
                        .tint(Theme.green)
                }
            } footer: {
                Text("Версія \(appVersion) · курси — НБУ")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .safeAreaInset(edge: .top, spacing: 0) {
            Text("Налаштування")
                .font(.system(size: 34, weight: .bold))
                .tracking(-1)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .background(Theme.bg)
        }
        .scrollDismissesKeyboard(.immediately)
        .task {
            await refreshServerStatus()
            if await BaseCurrency.refresh() { baseCurrency = BaseCurrency.code }
        }
        .onChange(of: isReviewReminderOn) { _, isOn in
            Task {
                if isOn {
                    if !(await MonthlyReviewReminder.enable()) {
                        isReviewReminderOn = false
                        isNotificationsDenied = true
                    }
                } else {
                    MonthlyReviewReminder.disable()
                }
            }
        }
        .onChange(of: isCheckInOn) { _, isOn in
            Task {
                if isOn {
                    let granted = await EveningCheckIn.enable()
                    if !granted {
                        isCheckInOn = false
                        isNotificationsDenied = true
                    }
                } else {
                    EveningCheckIn.disable()
                }
            }
        }
        .sheet(isPresented: $isBaseCurrencyOpen) {
            BaseCurrencySheet(onSaved: { code in
                baseCurrency = code
                onServerChanged()
            })
            .presentationDetents([.large])
            .presentationCornerRadius(34)
        }
        .sheet(isPresented: $isExportOpen) {
            ExportSheet(api: APIClient())
                .presentationDetents([.height(470)])
                .presentationCornerRadius(34)
        }
        .alert("Сповіщення вимкнені", isPresented: $isNotificationsDenied) {
            Button("Відкрити Параметри") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Не зараз", role: .cancel) {}
        } message: {
            Text("Щоб отримувати вечірнє нагадування, дозволь Kresvel надсилати сповіщення.")
        }
    }

    private var serverHost: String {
        let url = APIClient().baseURL
        return [url.host(), url.port.map(String.init)].compactMap { $0 }.joined(separator: ":")
    }

    private var serverSubtitle: String {
        switch serverStatus {
        case .checking:  "\(serverHost) · перевіряю…"
        case .connected: "\(serverHost) · підключено"
        case .unauthorized: "\(serverHost) · токен не підходить"
        case .offline:   "\(serverHost) · не відповідає"
        }
    }

    private var serverDotColor: Color {
        switch serverStatus {
        case .checking:  Theme.ink3
        case .connected: Theme.green
        case .unauthorized: Theme.warn
        case .offline:   Theme.red
        }
    }

    private func refreshServerStatus() async {
        serverStatus = .checking
        serverStatus = switch await APIClient().checkConnection() {
        case .ok: .connected
        case .unauthorized: .unauthorized
        case .offline: .offline
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

private struct SettingsRow<Accessory: View>: View {
    let symbol: String
    let color: Color
    let title: String
    var subtitle: String?
    var subtitleDot: Color?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    HStack(spacing: 5) {
                        if let subtitleDot {
                            Circle().fill(subtitleDot).frame(width: 7, height: 7)
                        }
                        Text(subtitle)
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            accessory
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
