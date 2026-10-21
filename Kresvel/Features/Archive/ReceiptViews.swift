import SwiftUI
import PDFKit

enum ReceiptImageCache {
    static let images = NSCache<NSNumber, UIImage>()
}

struct ReceiptThumbnail: View {
    let receipt: ReceiptDTO
    var cornerRadius: CGFloat = 12

    @State private var image: UIImage?
    @State private var didFail = false

    var body: some View {
        Theme.card2
            .overlay {
                if receipt.isPDF {
                    Image(systemName: "doc.richtext")
                        .font(.system(size: 30))
                        .foregroundStyle(Theme.ink3)
                } else if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if didFail {
                    Image(systemName: "photo.badge.exclamationmark").foregroundStyle(Theme.ink3)
                } else {
                    ProgressView()
                }
            }
        .task(id: receipt.id) { await loadImage() }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(alignment: .topLeading) {
            if receipt.isPDF {
                Text("PDF")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(hex: 0xE5484D), in: RoundedRectangle(cornerRadius: 5))
                    .padding(6)
            }
        }
    }
}

extension ReceiptThumbnail {
    private func loadImage() async {
        guard !receipt.isPDF, image == nil else { return }
        let key = NSNumber(value: receipt.id)
        if let cached = ReceiptImageCache.images.object(forKey: key) {
            image = cached
            return
        }
        guard let data = try? await APIClient().receiptFile(id: receipt.id),
              let loaded = UIImage(data: data)?.preparingThumbnail(of: CGSize(width: 400, height: 540)) else {
            didFail = true
            return
        }
        ReceiptImageCache.images.setObject(loaded, forKey: key)
        image = loaded
    }
}

struct ReturnBadge: View {
    let daysLeft: Int
    var showsIcon = true

    private var isUrgent: Bool { daysLeft <= ReturnReminder.daysBefore }

    var body: some View {
        HStack(spacing: 4) {
            if showsIcon { Image(systemName: "arrow.uturn.backward.circle.fill") }
            Text(daysLeft == 0 ? "останній день" : "\(daysLeft) \(Plural.days(daysLeft))")
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(isUrgent ? Theme.warn : Theme.ink2)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(isUrgent ? Theme.warnSoft : Theme.card2, in: Capsule())
    }
}

struct ReceiptCard: View {
    let receipt: ReceiptDTO
    var onOpen: () -> Void
    var onSetReturnDays: (Int) -> Void

    static let returnOptions = [14, 30, 60, 100]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button(action: onOpen) {
                ReceiptThumbnail(receipt: receipt)
                    .frame(width: 96, height: 128)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(.black.opacity(0.55), in: Circle())
                            .padding(6)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Відкрити фото чека")

            VStack(alignment: .leading, spacing: 8) {
                returnInfo
                Spacer(minLength: 0)
                Menu {
                    Picker("Термін повернення", selection: Binding(
                        get: { receipt.returnDays ?? 0 }, set: { onSetReturnDays($0) })) {
                        Text("Не відстежувати").tag(0)
                        ForEach(Self.returnOptions, id: \.self) { Text("\($0) \(Plural.days($0))").tag($0) }
                    }
                } label: {
                    Label(menuTitle, systemImage: "calendar.badge.clock")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accentText)
                }
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .card(radius: 24)
    }

    private var menuTitle: String {
        guard let days = receipt.returnDays else { return "Задати термін повернення" }
        return "Термін: \(days) \(Plural.days(days))"
    }

    @ViewBuilder
    private var returnInfo: some View {
        if receipt.returned {
            Label("Повернуто", systemImage: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.green)
        } else if let days = receipt.daysLeft(), let deadline = receipt.returnDeadline(), let total = receipt.returnDays {
            ReturnBadge(daysLeft: days)
            Text("До \(ReportDates.dayMonth(deadline))")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
            ProgressView(value: Double(max(total - days, 0)), total: Double(max(total, 1)))
                .tint(days <= ReturnReminder.daysBefore ? Theme.warn : Theme.accent)
            Text("\(max(total - days, 0)) з \(total) днів · куплено \(DayText.short(receipt.day))")
                .font(.system(size: 12))
                .foregroundStyle(Theme.ink2)
            if let text = ReturnReminder.reminderText(for: receipt) {
                Label(text, systemImage: "bell.badge.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.ink2)
            }
        } else if receipt.returnDays != nil {
            Text("Термін повернення минув")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink2)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label("Чек в архіві", systemImage: "archivebox.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(receipt.expenseCount) \(Plural.positions(receipt.expenseCount)) · \(DayText.short(receipt.day))")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }
        }
    }
}

struct ReceiptViewer: View {
    @State var receipt: ReceiptDTO
    let api: APIClient?
    var onChanged: (ReceiptDTO) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var data: Data?
    @State private var fileURL: URL?
    @State private var errorMessage: String?
    @State private var zoom: CGFloat = 1
    @State private var items: [Expense] = []
    @State private var isItemsOpen = false

    init(receipt: ReceiptDTO, api: APIClient?, onChanged: @escaping (ReceiptDTO) -> Void = { _ in }) {
        _receipt = State(initialValue: receipt)
        self.api = api
        self.onChanged = onChanged
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
        .safeAreaInset(edge: .top) { topBar }
        .safeAreaInset(edge: .bottom) { infoCard }
        .task { await load() }
        .sheet(isPresented: $isItemsOpen) {
            NavigationStack {
                List(items) { ExpenseRow(expense: $0, style: .list) }
                    .navigationTitle("Позиції чека")
                    .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder
    private var content: some View {
        if let data, receipt.isPDF {
            PDFKitView(data: data)
        } else if let data, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(zoom)
                .gesture(MagnifyGesture().onChanged { zoom = max(1, min($0.magnification, 4)) })
                .onTapGesture(count: 2) { withAnimation { zoom = 1 } }
                .padding(.horizontal, 16)
        } else if let errorMessage {
            Text(errorMessage).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center).padding()
        } else {
            ProgressView().tint(.white)
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: { glassIcon("xmark") }
                .accessibilityLabel("Закрити")
            Spacer()
            Text("Чек").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            Spacer()
            if let fileURL {
                ShareLink(item: fileURL) { glassIcon("square.and.arrow.up") }
            } else {
                glassIcon("square.and.arrow.up").opacity(0.4)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private func glassIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(.white.opacity(0.12), in: Circle())
    }

    private var infoCard: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(receipt.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                    Text([DetailDates.long(receipt.day), receipt.total.map { Money.format($0, receipt.currency ?? "EUR") }]
                            .compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                }
                Spacer()
                if let days = receipt.daysLeft() { ReturnBadge(daysLeft: days, showsIcon: false) }
            }
            HStack(spacing: 8) {
                Button { isItemsOpen = true } label: {
                    Text("Позиції · \(receipt.expenseCount)")
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .disabled(items.isEmpty)
                if receipt.daysLeft() != nil {
                    Button { Task { await markReturned() } } label: {
                        Text("Повернуто")
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                }
            }
            .font(.system(size: 15, weight: .semibold))
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }

    private func load() async {
        guard let api else { errorMessage = "Демо: файлу немає"; return }
        async let file = api.receiptFile(id: receipt.id)
        async let positions = api.expenses(receiptId: receipt.id, limit: 500)
        do {
            let loaded = try await file
            data = loaded
            let url = FileManager.default.temporaryDirectory
                .appending(path: "receipt-\(receipt.id).\(receipt.isPDF ? "pdf" : "jpg")")
            try loaded.write(to: url)
            fileURL = url
        } catch {
            errorMessage = error.localizedDescription
        }
        items = (try? await positions) ?? []
    }

    private func markReturned() async {
        guard let api else { receipt.returned = true; return }
        do {
            receipt = try await api.updateReceipt(id: receipt.id, ReceiptPatchDTO(returned: true))
            ReturnReminder.cancel(receiptId: receipt.id)
            onChanged(receipt)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct PDFKitView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.backgroundColor = .black
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
