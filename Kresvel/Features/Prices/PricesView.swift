import SwiftUI
import Charts

struct PricesView: View {
    @State private var report: PricesDTO?
    @State private var opened: ProductPriceDTO?
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        List {
            if let report {
                Section { BasketHeader(report: report) }
                if !report.products.isEmpty {
                    Section("Товари") {
                        ForEach(report.products) { product in
                            Button { opened = product } label: { ProductPriceRow(product: product) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay {
            if report == nil && errorMessage == nil {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Звожу назви товарів з чеків…").font(.system(size: 13)).foregroundStyle(Theme.ink2)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Ціни продуктів")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $opened) { product in
            ProductPriceDetail(product: product).presentationDetents([.medium])
        }
    }

    private func load() async {
        do {
            report = try await api.prices()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private func changeText(_ percent: Int) -> String {
    percent > 0 ? "+\(percent)%" : percent < 0 ? "\(percent)%" : "0%"
}

private func changeColor(_ percent: Int) -> Color {
    percent > 0 ? Theme.redText : percent < 0 ? Theme.green : Theme.ink2
}

struct BasketHeader: View {
    let report: PricesDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let basket = report.basketChangePercent {
                Text("Твій кошик").font(.system(size: 15)).foregroundStyle(Theme.ink2)
                Text(changeText(basket))
                    .font(.system(size: 40, weight: .bold)).monospacedDigit()
                    .foregroundStyle(changeColor(basket))
                Text("за рік, по \(report.tracked) товарах, які купуєш регулярно. Зважено на твої витрати: хліб, на який ідуть сотні, важить більше за кетчуп.")
                    .font(.system(size: 13)).foregroundStyle(Theme.ink2)
            } else {
                Text("Поки замало даних. Потрібні товари, куплені хоча б 3 рази з проміжком у півтора місяця, — фотографуй чеки, і картина з'явиться.")
                    .font(.system(size: 14)).foregroundStyle(Theme.ink2)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ProductPriceRow: View {
    let product: ProductPriceDTO

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.product.capitalizedFirst).font(.system(size: 16)).foregroundStyle(Theme.ink)
                Text("\(Money.format(product.oldPrice, product.currency)) → \(Money.format(product.newPrice, product.currency)) · \(product.count) покуп.")
                    .font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2)
            }
            Spacer()
            Sparkline(points: product.history).frame(width: 60, height: 24)
            Text(changeText(product.changePercent))
                .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundStyle(changeColor(product.changePercent))
                .frame(width: 52, alignment: .trailing)
        }
        .contentShape(Rectangle())
    }
}

struct Sparkline: View {
    let points: [PricePointDTO]

    var body: some View {
        Chart(points, id: \.self) {
            LineMark(x: .value("Дата", $0.date), y: .value("Ціна", $0.value)).interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .foregroundStyle(Theme.ink3)
    }
}

struct ProductPriceDetail: View {
    let product: ProductPriceDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(product.product.capitalizedFirst).font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Text(changeText(product.changePercent)).font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(changeColor(product.changePercent))
            }
            Chart(product.history, id: \.self) {
                LineMark(x: .value("Дата", $0.date), y: .value("Ціна", $0.value)).interpolationMethod(.monotone)
                PointMark(x: .value("Дата", $0.date), y: .value("Ціна", $0.value))
            }
            .foregroundStyle(Theme.accent)
            .frame(height: 180)
            Text("Ціна за штуку в кожній покупці. Порівнюємо медіану перших покупок (\(Money.format(product.oldPrice, product.currency))) з медіаною останніх (\(Money.format(product.newPrice, product.currency))) — одна акція картину не зіпсує. Для вагових товарів ціна залежить від ваги, тож зміна приблизна.")
                .font(.system(size: 12)).foregroundStyle(Theme.ink2)
        }
        .padding(20)
    }
}
