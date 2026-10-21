import SwiftUI

struct RootView: View {
    @State private var tab: AppTab = .home
    @AppStorage(SettingsKey.theme) private var theme: AppTheme = .system
    @AppStorage(SettingsKey.onboardingDone) private var isOnboardingDone = false
    @AppStorage(SettingsKey.hideAmounts) private var hideAmounts = false
    @AppStorage(SettingsKey.role) private var role = "owner"
    @State private var isChatOpen = false
    @State private var chat = ChatViewModel.live()
    @State private var home = HomeViewModel(api: APIClient())
    @State private var expenses = ExpensesViewModel(api: APIClient())
    @State private var reports = ReportsViewModel(api: APIClient())
    @State private var openedExpense: Expense?
    @State private var isNewExpenseOpen = false
    @State private var isScanOpen = false
    @State private var isArchiveOpen = false
    @State private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase
    @State private var scanAfterChat = false
    @State private var repeatedCount = 0
    @State private var repeatFailed = false
    @State private var isSettingsOpen = false

    var body: some View {
        Group {
            if role == "partner" {
                PartnerRootView(onServerChanged: { Task { await PartnerRole.refresh() } })
            } else {
                ownerBody
            }
        }
        .task { await PartnerRole.refresh() }
        .task {
            WatchSync.shared.start()
            OfflineQueue.shared.onSent = reloadAll
            OfflineQueue.shared.startMonitoring()
            await OfflineQueue.shared.flush()
        }
    }

    private var ownerBody: some View {
        NavigationStack {
            tabs
                .id(hideAmounts)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(item: $openedExpense) { expense in
                    ExpenseDetailView(expense: expense, api: APIClient(), onChanged: reloadAll)
                }
                .navigationDestination(isPresented: $isArchiveOpen) {
                    ReceiptsArchiveView(api: APIClient())
                }
        }
        .fullScreenCover(isPresented: $isChatOpen, onDismiss: chatClosed) {
            ChatView(model: chat, onCamera: {
                scanAfterChat = true
                isChatOpen = false
            })
        }
        .sheet(isPresented: $isSettingsOpen) {
            NavigationStack {
                SettingsView(onServerChanged: reloadAll)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Готово") { isSettingsOpen = false } }
                    }
            }
            .preferredColorScheme(theme.colorScheme)
        }
        .sheet(isPresented: $isNewExpenseOpen) {
            ExpenseFormView(mode: .create, api: APIClient()) { _ in reloadAll() }
        }
        .receiptScanner(isPresented: $isScanOpen, api: APIClient(),
                        onSaved: { _ in reloadAll() },
                        onManual: { isNewExpenseOpen = true })
        .preferredColorScheme(theme.colorScheme)
        .overlay {
            if lock.isLocked {
                LockScreen(errorMessage: lock.errorMessage) { Task { await lock.unlock() } }
            } else if scenePhase != .active && AppLock.isEnabled {
                LockScreen()
            }
        }
        .task { await lock.unlock() }
        .task {
            let currencyChanged = await BaseCurrency.refresh()
            let categoriesChanged = await CustomCategories.refresh()
            if currencyChanged || categoriesChanged { reloadAll() }
            if let subscriptions = try? await APIClient().subscriptions(), !subscriptions.active.isEmpty {
                await SubscriptionReminder.reschedule(subscriptions.active)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                lock.lockIfEnabled()
                if lock.isLocked {
                    isChatOpen = false
                    isNewExpenseOpen = false
                    isScanOpen = false
                    isSettingsOpen = false
                }
            case .active:
                if lock.isLocked { Task { await lock.unlock() } }
                Task { await OfflineQueue.shared.flush() }
            default:
                break
            }
        }
        .sensoryFeedback(.success, trigger: repeatedCount)
        .alert("Не вдалося записати", isPresented: $repeatFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Сервер не прийняв витрату. Спробуй ще раз або додай вручну.")
        }
        .onChange(of: hideAmounts) { reloadAll() }
        .fullScreenCover(isPresented: Binding(get: { !isOnboardingDone }, set: { isOnboardingDone = !$0 })) {
            OnboardingView(onFinish: { isOnboardingDone = true })
        }
    }

    private var tabs: some View {
        ZStack(alignment: .bottom) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            LinearGradient(stops: [.init(color: Theme.bg, location: 0.4),
                                   .init(color: Theme.bg.opacity(0), location: 1)],
                           startPoint: .bottom, endPoint: .top)
                .frame(height: 120)
                .allowsHitTesting(false)
                .ignoresSafeArea(edges: .bottom)

            AgentTabBar(selection: $tab,
                        onAgentTap: { isChatOpen = true },
                        onScan: { isScanOpen = true },
                        onManual: { isNewExpenseOpen = true })
                .padding(.horizontal, 14)
                .padding(.bottom, 4)
        }
        .background(Theme.bg.ignoresSafeArea())
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .home:
            HomeView(model: home,
                     onWrite: { isChatOpen = true },
                     onScanReceipt: { isScanOpen = true },
                     onOpenReports: { tab = .reports },
                     onOpenAll: { tab = .expenses },
                     onOpenExpense: { openedExpense = $0 },
                     onAsk: openChat(with:),
                     onOpenSettings: { isSettingsOpen = true },
                     onRepeat: repeatExpense)
        case .expenses:
            ExpensesView(model: expenses,
                         onAskAgent: openChat(with:),
                         onAdd: { isNewExpenseOpen = true },
                         onOpen: { openedExpense = $0 },
                         onOpenArchive: { isArchiveOpen = true },
                         onRepeat: repeatExpense)
        case .reports:
            ReportsView(model: reports, onScanReceipt: { isScanOpen = true })
        case .plan:
            PlanView(home: home, onChanged: reloadAll)
        }
    }
}

extension RootView {
    func openChat(with text: String) {
        if !text.isEmpty { chat.input = text }
        isChatOpen = true
    }

    func chatClosed() {
        reloadAll()
        if scanAfterChat {
            scanAfterChat = false
            isScanOpen = true
        }
    }

    func repeatExpense(_ expense: Expense) {
        Task {
            if await ExpenseActions.repeatToday(expense) {
                repeatedCount += 1
                reloadAll()
            } else {
                repeatFailed = true
            }
        }
    }

    func reloadAll() {
        Task {
            await home.load()
            await expenses.load()
            await reports.load()
        }
    }
}

struct ComingSoonView: View {
    let title: String
    let symbol: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 40))
                .foregroundStyle(Theme.accentText)
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("Скоро буде")
                .foregroundStyle(Theme.ink2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }
}

#Preview {
    RootView()
}
