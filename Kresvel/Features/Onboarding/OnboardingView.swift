import SwiftUI
import Charts

struct OnboardingView: View {
    var onFinish: () -> Void

    @AppStorage(SettingsKey.userName) private var userName = ""
    @State private var page = 0
    @FocusState private var isNameFocused: Bool

    private let lastPage = 3

    var body: some View {
        ZStack(alignment: .top) {
            RadialGradient(colors: [Theme.accent.opacity(0.22), .clear], center: .init(x: 0.3, y: 0.15),
                           startRadius: 0, endRadius: 360)
                .ignoresSafeArea()
                .opacity(page < lastPage ? 1 : 0)

            TabView(selection: $page) {
                FeaturePage(title: "Пиши як другу",
                            text: "Без форм і полів. Агент сам розкладе покупку на суму, категорію, магазин і дату.") {
                    WriteIllustration()
                }
                .tag(0)
                FeaturePage(title: "Сфотографуй чек",
                            text: "Фото або PDF — словацькою, чеською, англійською чи українською. Позиції з'являться списком.") {
                    ReceiptIllustration()
                }
                .tag(1)
                FeaturePage(title: "Питай про витрати",
                            text: "Агент відповість цифрами, а графіки чекають у «Звітах» — за тиждень, місяць чи рік.") {
                    ReportIllustration()
                }
                .tag(2)
                namePage.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            if page < lastPage {
                HStack {
                    Spacer()
                    Button("Пропустити") { withAnimation { page = lastPage } }
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.ink2)
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
            }
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .background(Theme.bg.ignoresSafeArea())
        .onChange(of: page) { _, newPage in isNameFocused = newPage == lastPage }
    }

    private var namePage: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Як тебе звати?")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-1)
                    .foregroundStyle(Theme.ink)
                Text("Так агент і Головна звертатимуться до тебе. Змінити можна в Налаштуваннях.")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ink2)
            }
            .padding(.horizontal, 8)

            TextField("Ім'я", text: $userName)
                .font(.system(size: 20, weight: .semibold))
                .textContentType(.givenName)
                .submitLabel(.done)
                .focused($isNameFocused)
                .onSubmit(onFinish)
                .padding(.horizontal, 16)
                .frame(height: 60)
                .card(radius: 20)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "eurosign.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accentText)
                Text("Підсумки рахуємо в євро. Гривні, крони й злоті перерахуємо за курсом НБУ на дату покупки.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.ink2)
            }
            .padding(14)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 80)
    }

    private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 18) {
            if page < lastPage {
                HStack(spacing: 6) {
                    ForEach(0..<lastPage, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? Theme.accent : Theme.line2)
                            .frame(width: index == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.snappy, value: page)
            }
            Button {
                if page < lastPage { withAnimation { page += 1 } } else { onFinish() }
            } label: {
                Text(page < lastPage ? "Далі" : "Почати")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
    }
}

private struct FeaturePage<Illustration: View>: View {
    let title: String
    let text: String
    @ViewBuilder var illustration: Illustration

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            illustration
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(title)
                .font(.system(size: 34, weight: .bold))
                .tracking(-1)
                .foregroundStyle(Theme.ink)
            Text(text)
                .font(.system(size: 17))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 28)
        .padding(.top, 60)
    }
}

private struct WriteIllustration: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            UserBubble(text: "вчора в NewYorker купив джинси за 39.99 і футболку за 12")
            VStack(spacing: 0) {
                Label("Зберегти 2 витрати?", systemImage: "plus.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                ForEach([["Джинси", "39,99 €"], ["Футболка", "12,00 €"]], id: \.self) { row in
                    FormDivider()
                    HStack(spacing: 12) {
                        CategoryIcon(category: .clothes, size: 34)
                        Text(row[0]).font(.system(size: 15, weight: .medium))
                        Spacer()
                        Text(row[1]).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
            .card(radius: 22)
            .rotationEffect(.degrees(-2))
            .padding(.trailing, 18)

            Label("Без твого «так» нічого не збережеться", systemImage: "checkmark.shield.fill")
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
                .padding(.vertical, 6)
                .padding(.horizontal, 12)
                .background(Theme.card, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ReceiptIllustration: View {
    @State private var scanned = false

    var body: some View {
        ZStack {
            VStack(spacing: 10) {
                ForEach(0..<9, id: \.self) { index in
                    HStack {
                        Capsule().fill(Theme.line2).frame(width: CGFloat([90, 70, 110, 60, 95, 80, 70, 100, 65][index]), height: 7)
                        Spacer()
                        Capsule().fill(Theme.line2).frame(width: 34, height: 7)
                    }
                }
            }
            .padding(22)
            .frame(width: 220, height: 300)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
            .shadow(color: Color(red: 0.04, green: 0.08, blue: 0.24).opacity(0.3), radius: 25, y: 18)
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Theme.accent)
                    .frame(height: 2)
                    .shadow(color: Theme.accent, radius: 8)
                    .offset(y: scanned ? 280 : 20)
            }
            .rotationEffect(.degrees(3))

            HStack(spacing: 4) {
                ForEach(["SK", "CZ", "UA"], id: \.self) { code in
                    Text(code)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Theme.card, in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            Label("Lidl · 9 позицій · 22,38 €", systemImage: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .card(radius: 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { scanned = true }
        }
    }
}

private struct ReportIllustration: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 14) {
            UserBubble(text: "скільки пішло на ресторани?")
            HStack(spacing: 18) {
                Chart(MockData.monthByCategory) { item in
                    SectorMark(angle: .value("Сума", item.total), innerRadius: .ratio(0.7), angularInset: 1.5)
                        .cornerRadius(3)
                        .foregroundStyle(item.category == .restaurants ? item.category.color : item.category.color.opacity(0.25))
                }
                .chartLegend(.hidden)
                .frame(width: 150, height: 150)
                .chartBackground { _ in
                    VStack(spacing: 1) {
                        Text("Ресторани").font(.system(size: 12)).foregroundStyle(Theme.ink2)
                        Text("236,80 €").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.ink)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("+30%")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.redText)
                    Text("ніж зазвичай у жовтні")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .card(radius: 24)
        }
    }
}

#Preview {
    OnboardingView(onFinish: {})
}
