import SwiftUI

enum PartnerRole {
    static var isPartner: Bool { UserDefaults.standard.string(forKey: SettingsKey.role) == "partner" }

    static func refresh(api: APIClient = APIClient()) async {
        guard let me = try? await api.me() else { return }
        UserDefaults.standard.set(me.role, forKey: SettingsKey.role)
    }
}

enum ConnectCode {
    private static let prefix = "KRESVEL1"

    static func make(url: String, token: String) -> String { "\(prefix) \(url) \(token)" }

    static func parse(_ text: String) -> (url: String, token: String)? {
        let parts = text.split(separator: " ").map(String.init)
        guard parts.count == 3, parts[0] == prefix else { return nil }
        return (parts[1], parts[2])
    }
}

enum SharedConnection {
    private static let urlKey = "sharedServerURL"
    private static let tokenAccount = "sharedToken"
    private static let mirrorKey = "sharedMirroredExpenses"

    static var url: URL? { UserDefaults.standard.string(forKey: urlKey).flatMap(URL.init(string:)) }
    private static var token: String { Keychain.read(tokenAccount) ?? "" }
    static var isRemote: Bool { url != nil && !token.isEmpty }

    static func client() -> APIClient {
        if isRemote, let url { return APIClient(baseURL: url, token: token) }
        return APIClient()
    }

    static func connect(code text: String) async throws -> String {
        guard let code = ConnectCode.parse(text), let url = URL(string: code.url) else {
            throw ConnectError.notACode
        }
        let me = try await APIClient(baseURL: url, token: code.token).me()
        guard me.role == "partner" else { throw ConnectError.notAPartnerToken }
        UserDefaults.standard.set(url.absoluteString, forKey: urlKey)
        Keychain.save(code.token, for: tokenAccount)
        return me.partnerName ?? "партнер"
    }

    static func disconnect() {
        UserDefaults.standard.removeObject(forKey: urlKey)
        UserDefaults.standard.removeObject(forKey: mirrorKey)
        Keychain.save("", for: tokenAccount)
    }

    private static var mirrors: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: mirrorKey) as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: mirrorKey) }
    }
    static func remember(sharedId: Int, expenseId: Int) { mirrors[String(sharedId)] = expenseId }
    static func mirrored(sharedId: Int) -> Int? { mirrors[String(sharedId)] }
    static func forget(sharedId: Int) { mirrors[String(sharedId)] = nil }

    enum ConnectError: LocalizedError {
        case notACode, notAPartnerToken
        var errorDescription: String? {
            switch self {
            case .notACode: "Це не код підключення Kresvel."
            case .notAPartnerToken: "Цей код не від спільного бюджету. Попроси новий QR у «Спільний бюджет»."
            }
        }
    }
}

struct SharedBudgetView: View {
    @State private var overview: SharedOverviewDTO?
    @State private var month = ReviewMonth.key(.now)
    @State private var adding = false
    @State private var editingLimit = false
    @State private var confirmSettle = false
    @State private var errorMessage: String?
    private let api = SharedConnection.client()

    private var partnerName: String { overview?.partnerName ?? "партнер" }

    var body: some View {
        List {
            Section { monthSwitcher }.listRowBackground(Color.clear)
            if let overview {
                Section { header(overview) }
                Section { balance(overview) }
                Section(overview.expenses.isEmpty ? "" : "Витрати") {
                    if overview.expenses.isEmpty {
                        Text("Спільних витрат цього місяця ще нема. Натисни «+»: що купили, скільки й хто платив.")
                            .font(.system(size: 14)).foregroundStyle(Theme.ink2)
                    }
                    ForEach(overview.expenses) { expense in
                        SharedExpenseRow(expense: expense, partnerName: partnerName)
                            .swipeActions {
                                if !expense.settled {
                                    Button("Видалити", role: .destructive) { Task { await delete(expense) } }
                                }
                            }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay { if overview == nil && errorMessage == nil { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Спільне")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Нова спільна витрата")
        }
        .task(id: month) { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $adding) {
            AddSharedExpenseSheet(partnerName: partnerName) { fresh in
                month = fresh.month
                overview = fresh
            }
        }
        .sheet(isPresented: $editingLimit) {
            SharedLimitSheet(current: overview?.limit) { limit in
                Task {
                    do { try await api.setSharedBudget(limit); await load() }
                    catch { errorMessage = error.localizedDescription }
                }
            }
            .presentationDetents([.height(240)])
        }
        .confirmationDialog("Розрахувались?", isPresented: $confirmSettle, titleVisibility: .visible) {
            Button("Так, ми квити") { Task { await settle() } }
        } message: {
            Text("Усі відкриті спільні витрати позначаться як розраховані. Баланс стане нульовим.")
        }
    }

    private var monthSwitcher: some View {
        HStack {
            Button { month = ReviewMonth.shift(month, by: -1) } label: { Image(systemName: "chevron.left") }
            Spacer()
            Text(monthTitle).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
            Spacer()
            Button { month = ReviewMonth.shift(month, by: 1) } label: { Image(systemName: "chevron.right") }
                .disabled(month >= ReviewMonth.key(.now))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.accentText)
    }

    private var monthTitle: String {
        month == ReviewMonth.key(.now) ? "Цей місяць" : month
    }

    private func header(_ o: SharedOverviewDTO) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Money.format(o.total, o.currency)).font(.system(size: 28, weight: .bold)).monospacedDigit()
                    .foregroundStyle(Theme.ink)
                if let limit = o.limit {
                    Text("з \(Money.format(limit, o.currency))").font(.system(size: 15)).foregroundStyle(Theme.ink2)
                }
                Spacer()
                Button(o.limit == nil ? "Ліміт" : "Змінити") { editingLimit = true }
                    .font(.system(size: 14, weight: .medium)).buttonStyle(.borderless).foregroundStyle(Theme.accentText)
            }
            if let percent = o.percent {
                ProgressView(value: min(Double(percent), 100), total: 100)
                    .tint(percent >= 100 ? Theme.red : percent >= 80 ? Theme.warn : Theme.accent)
            }
            Text("Твоя частина: \(Money.format(o.myPart, o.currency))")
                .font(.system(size: 13)).foregroundStyle(Theme.ink2)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func balance(_ o: SharedOverviewDTO) -> some View {
        switch o.direction {
        case "they_owe_me":
            Label("\(partnerName.capitalized) повертає тобі \(Money.format(o.balance, o.currency))", systemImage: "arrow.down.circle.fill")
                .foregroundStyle(Theme.green)
        case "i_owe":
            Label("Ти повертаєш \(Money.format(o.balance, o.currency)) · \(partnerName.capitalized)", systemImage: "arrow.up.circle.fill")
                .foregroundStyle(Theme.warn)
        default:
            Label("Ви квити", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.ink2)
        }
        if o.direction != "even" {
            Button("Розрахувались") { confirmSettle = true }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accentText)
        }
    }

    private func load() async {
        do {
            let requested = month
            let fresh = try await api.shared(month: requested)
            guard requested == month else { return }
            overview = fresh
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ expense: SharedExpenseDTO) async {
        do {
            try await api.deleteShared(id: expense.id)
            if let mine = SharedConnection.mirrored(sharedId: expense.id) {
                try? await APIClient().deleteExpense(id: mine)
                SharedConnection.forget(sharedId: expense.id)
            }
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func settle() async {
        do { try await api.settleShared(); await load() }
        catch { errorMessage = error.localizedDescription }
    }
}

struct SharedExpenseRow: View {
    let expense: SharedExpenseDTO
    let partnerName: String

    var body: some View {
        let category = ExpenseCategory(rawValue: expense.category) ?? .other
        HStack(spacing: 12) {
            Image(systemName: category.symbol)
                .font(.system(size: 15)).foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(category.color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.item).font(.system(size: 15)).foregroundStyle(Theme.ink)
                Text("оплата: \(expense.paidByMe ? "ти" : partnerName.capitalized) · твоя частина \(Money.format(expense.myShare, expense.currency))")
                    .font(.system(size: 12)).foregroundStyle(Theme.ink2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.format(expense.amount, expense.currency)).font(.system(size: 15, weight: .semibold))
                    .monospacedDigit().foregroundStyle(Theme.ink)
                if expense.settled {
                    Text("розраховано").font(.system(size: 11)).foregroundStyle(Theme.green)
                }
            }
        }
    }
}

struct AddSharedExpenseSheet: View {
    let partnerName: String
    var onSaved: (SharedOverviewDTO) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var item = ""
    @State private var amount: Decimal?
    @State private var currency = BaseCurrency.code
    @State private var category: ExpenseCategory = .groceries
    @State private var spentOn = Date.now
    @State private var paidByMe = true
    @State private var myShare = 50.0
    @State private var saving = false
    @State private var errorMessage: String?
    private let api = SharedConnection.client()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Що купили", text: $item)
                    HStack {
                        TextField("Сума", value: $amount, format: .number).keyboardType(.decimalPad)
                        Picker("", selection: $currency) {
                            ForEach(Money.currencies, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                    Picker("Категорія", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    DatePicker("Дата", selection: $spentOn, in: ...Date.now, displayedComponents: .date)
                }
                Section("Хто платив") {
                    Picker("", selection: $paidByMe) {
                        Text("Я").tag(true)
                        Text(partnerName.capitalized).tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Slider(value: $myShare, in: 0...100, step: 5)
                    if let amount, amount > 0 {
                        let mine = amount * Decimal(myShare) / 100
                        Text("Моя частина \(Money.format(mine, currency)), \(partnerName) \(Money.format(amount - mine, currency))")
                            .font(.system(size: 13)).foregroundStyle(Theme.ink2)
                    }
                } header: {
                    Text("Моя частка: \(Int(myShare))%")
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(Theme.redText) }
                }
            }
            .navigationTitle("Спільна витрата")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") { Task { await save() } }
                        .disabled(item.trimmingCharacters(in: .whitespaces).isEmpty || (amount ?? 0) <= 0 || saving)
                }
            }
        }
    }

    private func save() async {
        guard let amount else { return }
        saving = true
        defer { saving = false }
        do {
            let fresh = try await api.addShared(item: item.trimmingCharacters(in: .whitespaces), amount: amount,
                                                currency: currency, category: category.rawValue, spentOn: spentOn,
                                                paidByMe: paidByMe, mySharePercent: Int(myShare))
            onSaved(fresh)
            if SharedConnection.isRemote { try await mirrorMyShare(fresh) }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension AddSharedExpenseSheet {
    fileprivate func mirrorMyShare(_ fresh: SharedOverviewDTO) async throws {
        guard let id = fresh.createdId, let created = fresh.expenses.first(where: { $0.id == id }),
              created.myShare > 0 else { return }
        let draft = NewExpenseDTO(item: created.item, amount: created.myShare, quantity: 1, currency: created.currency,
                                  category: created.category, merchant: nil, spentOn: APIDates.day(created.spentOn))
        do {
            let saved = try await APIClient().createExpense(draft)
            SharedConnection.remember(sharedId: id, expenseId: saved.id)
        } catch {
            throw MirrorError(underlying: error)
        }
    }

    struct MirrorError: LocalizedError {
        let underlying: Error
        var errorDescription: String? {
            "Спільну витрату збережено, але твою частку у твої витрати — ні: \(underlying.localizedDescription)"
        }
    }
}

struct SharedLimitSheet: View {
    let current: Decimal?
    var onSave: (Decimal?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var limit: Decimal?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Ліміт на спільне за місяць").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink)
            HStack {
                TextField("Без ліміту", value: $limit, format: .number)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 28, weight: .semibold))
                Text(BaseCurrency.symbol).font(.system(size: 22)).foregroundStyle(Theme.ink2)
            }
            HStack {
                if current != nil {
                    Button("Прибрати ліміт", role: .destructive) { onSave(nil); dismiss() }
                }
                Spacer()
                Button("Зберегти") { onSave(limit); dismiss() }
                    .buttonStyle(.borderedProminent)
                    .disabled((limit ?? 0) <= 0)
            }
        }
        .padding(20)
        .onAppear { limit = current }
    }
}

struct PartnerSettingsView: View {
    @State private var partner: PartnerDTO?
    @State private var loaded = false
    @State private var name = "Настя"
    @State private var invite: PartnerInviteDTO?
    @State private var confirmRevoke = false
    @State private var errorMessage: String?
    @State private var isRemote = SharedConnection.isRemote
    @State private var isScanning = false
    @AppStorage(SettingsKey.userName) private var userName = ""
    private let api = APIClient()

    var body: some View {
        List {
            if isRemote {
                remoteSections
            } else {
                ownSections
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay { if !loaded && !isRemote && errorMessage == nil { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Спільний бюджет")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { if !isRemote { await load() } }
        .confirmationDialog("Забрати доступ?", isPresented: $confirmRevoke, titleVisibility: .visible) {
            Button("Забрати", role: .destructive) { Task { await revoke() } }
        } message: {
            Text("Телефон партнера більше не підключиться. Спільні витрати лишаться в історії.")
        }
        .fullScreenCover(isPresented: $isScanning) {
            ZStack(alignment: .topTrailing) {
                BarcodeScanner { payload, _ in
                    isScanning = false
                    Task { await connect(payload) }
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

    @ViewBuilder
    private var remoteSections: some View {
        Section {
            NavigationLink { SharedBudgetView() } label: {
                Label("Спільні витрати", systemImage: "person.2.fill")
            }
        } footer: {
            Text("Спільне — на сервері партнера (\(SharedConnection.url?.host() ?? "")). Твоя частка кожної спільної витрати сама потрапляє у твої витрати.")
        }
        Section {
            Button("Відключитись", role: .destructive) {
                SharedConnection.disconnect()
                isRemote = false
                Task { await load() }
            }
        }
    }

    @ViewBuilder
    private var ownSections: some View {
            if let partner, partner.active {
                Section {
                    NavigationLink { SharedBudgetView() } label: {
                        Label("Спільні витрати з \(partner.name)", systemImage: "person.2.fill")
                    }
                }
            }
            if let invite {
                Section {
                    VStack(spacing: 12) {
                        BarcodeView(code: ConnectCode.make(url: APIClient().baseURL.absoluteString, token: invite.token),
                                    symbology: "qr")
                            .frame(width: 220, height: 220)
                            .padding(12)
                            .background(.white, in: RoundedRectangle(cornerRadius: 16))
                        Text("\(invite.name): Планування → Спільний бюджет → «Сканувати QR партнера». Без свого сервера — Налаштування → Сервер → «Сканувати QR». Код показується лише зараз; загубиться — створиш новий.")
                            .font(.system(size: 13)).foregroundStyle(Theme.ink2)
                            .multilineTextAlignment(.center)
                        Button("Скопіювати код", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = ConnectCode.make(url: APIClient().baseURL.absoluteString,
                                                                           token: invite.token)
                        }
                        .font(.system(size: 14, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Section {
                if partner == nil || partner?.active == false {
                    TextField("Ім'я", text: $name)
                }
                Button(partner?.active == true ? "Новий QR для \(partner?.name ?? name)" : "Запросити") {
                    Task { await createInvite() }
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                if partner?.active == true {
                    Button("Забрати доступ", role: .destructive) { confirmRevoke = true }
                }
            } footer: {
                Text("Партнер бачить лише спільні витрати й баланс. Твої особисті витрати, доходи й чат з агентом для нього закриті.")
            }
            if partner?.active != true {
                Section {
                    Button("Сканувати QR партнера", systemImage: "qrcode.viewfinder") { isScanning = true }
                    Button("Вставити код", systemImage: "doc.on.clipboard") {
                        Task { await connect(UIPasteboard.general.string ?? "") }
                    }
                } header: {
                    Text("Або приєднатись")
                } footer: {
                    Text("Якщо спільний бюджет веде партнер на своєму сервері: відскануй його QR, і твій застосунок лишиться твоїм, а спільне додасться другим підключенням.")
                }
            }
    }

    private func connect(_ text: String) async {
        do {
            _ = try await SharedConnection.connect(code: text)
            isRemote = true
            invite = nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func load() async {
        do {
            partner = try await api.partner()
            if let partner { name = partner.name }
            loaded = true
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createInvite() async {
        do {
            invite = try await api.invitePartner(name: name.trimmingCharacters(in: .whitespaces), ownerName: userName)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func revoke() async {
        do { try await api.revokePartner(); invite = nil; await load() }
        catch { errorMessage = error.localizedDescription }
    }
}

struct PartnerRootView: View {
    var onServerChanged: () -> Void

    var body: some View {
        NavigationStack {
            SharedBudgetView()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        NavigationLink { ServerSettingsView(onSaved: onServerChanged) } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("Сервер")
                    }
                }
        }
    }
}
