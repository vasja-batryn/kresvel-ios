import SwiftUI

@Observable
final class ReceiptsArchiveModel {
    enum Filter: Hashable { case all, returns, pdf }

    var receipts: [ReceiptDTO] = []
    var filter: Filter = .all
    var isLoading = false
    var errorMessage: String?
    private let api: APIClient?

    init(api: APIClient?) { self.api = api }

    var returnable: [ReceiptDTO] { receipts.filter { $0.daysLeft() != nil } }

    func count(_ filter: Filter) -> Int { items(for: filter).count }

    private func items(for filter: Filter) -> [ReceiptDTO] {
        switch filter {
        case .all: receipts
        case .returns: returnable.sorted { ($0.daysLeft() ?? 0) < ($1.daysLeft() ?? 0) }
        case .pdf: receipts.filter(\.isPDF)
        }
    }

    struct Section: Identifiable {
        let month: Date
        let receipts: [ReceiptDTO]
        var id: Date { month }
    }

    var sections: [Section] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: items(for: filter)) {
            calendar.dateInterval(of: .month, for: $0.day)?.start ?? $0.day
        }
        return grouped.keys.sorted(by: >).map { Section(month: $0, receipts: grouped[$0] ?? []) }
    }

    func load() async {
        guard let api else { return }
        isLoading = receipts.isEmpty
        defer { isLoading = false }
        do {
            receipts = try await api.receipts()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func replace(_ receipt: ReceiptDTO) {
        if let index = receipts.firstIndex(where: { $0.id == receipt.id }) { receipts[index] = receipt }
    }
}

struct ReceiptsArchiveView: View {
    @State private var model: ReceiptsArchiveModel
    @State private var opened: ReceiptDTO?
    let api: APIClient?

    init(api: APIClient?) {
        self.api = api
        _model = State(initialValue: ReceiptsArchiveModel(api: api))
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Фільтр", selection: $model.filter) {
                    Text("Усі · \(model.count(.all))").tag(ReceiptsArchiveModel.Filter.all)
                    Text("Повернення · \(model.count(.returns))").tag(ReceiptsArchiveModel.Filter.returns)
                    Text("PDF · \(model.count(.pdf))").tag(ReceiptsArchiveModel.Filter.pdf)
                }
                .pickerStyle(.segmented)

                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.redText)
                }

                if model.isLoading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else if model.sections.isEmpty {
                    emptyState
                } else {
                    ForEach(model.sections) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(ReportDates.monthYear(section.month))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.ink2)
                                .textCase(.uppercase)
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(section.receipts) { receipt in
                                    Button { opened = receipt } label: { tile(receipt) }
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .navigationTitle("Архів чеків")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .refreshable { await model.load() }
        .task { await model.load() }
        .fullScreenCover(item: $opened) { receipt in
            ReceiptViewer(receipt: receipt, api: api) { model.replace($0) }
        }
    }

    private func tile(_ receipt: ReceiptDTO) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ReceiptThumbnail(receipt: receipt)
                .aspectRatio(3/4, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    if let days = receipt.daysLeft() {
                        ReturnBadge(daysLeft: days, showsIcon: false).padding(5)
                    }
                }
            Text(receipt.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Text([DayText.short(receipt.day), receipt.total.map { Money.format($0, receipt.currency ?? "EUR") }]
                    .compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 11))
                .foregroundStyle(Theme.ink2)
                .lineLimit(1)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "archivebox")
                .font(.system(size: 40))
                .foregroundStyle(Theme.ink3)
            Text(model.filter == .returns ? "Немає чеків, які ще можна повернути" : "Тут з'являться збережені чеки")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text("Кожен чек, зчитаний з фото чи PDF, автоматично потрапляє сюди.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }
}
