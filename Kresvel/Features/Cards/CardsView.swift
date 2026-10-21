import SwiftUI
import VisionKit
import Vision

struct CardsView: View {
    @State private var cards: [LoyaltyCardDTO]?
    @State private var showing: LoyaltyCardDTO?
    @State private var adding = false
    @State private var errorMessage: String?
    private let api = APIClient()
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let cards, cards.isEmpty {
                    Text("Карток ще немає. Натисни «+» і відскануй штрихкод з пластикової картки — далі вона житиме тут, а агент покаже її на прохання «покажи картку Billa».")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.ink2)
                }
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(cards ?? []) { card in
                        Button { showing = card } label: { CardTile(card: card) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Видалити", systemImage: "trash", role: .destructive) {
                                    Task { await delete(card) }
                                }
                            }
                    }
                }
                if let errorMessage {
                    Text(errorMessage).font(.system(size: 14)).foregroundStyle(Theme.redText)
                }
            }
            .padding(16)
        }
        .overlay { if cards == nil && errorMessage == nil { ProgressView() } }
        .background(Theme.bg)
        .navigationTitle("Картки")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            Button { adding = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("Додати картку")
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $showing, onDismiss: { Task { await load() } }) { CardDisplayView(card: $0) }
        .sheet(isPresented: $adding) {
            AddCardSheet { Task { await load() } }
        }
    }

    private func load() async {
        do {
            cards = try await api.cards()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ card: LoyaltyCardDTO) async {
        do {
            try await api.deleteCard(id: card.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension LoyaltyCardDTO {
    var tint: Color { Color(hexString: color) ?? Color(hex: 0x495057) }

    var statsText: String {
        guard visits > 0 else { return "Покупок за 3 місяці не знайдено" }
        var parts = ["\(visits) \(Plural.days(visits)) з покупками"]
        if spentThisMonth > 0 { parts.append("\(Money.format(spentThisMonth, currency)) цього місяця") }
        return parts.joined(separator: " · ")
    }
}

extension Color {
    init?(hexString: String?) {
        guard let hexString, hexString.hasPrefix("#"), let value = UInt32(hexString.dropFirst(), radix: 16) else { return nil }
        self.init(hex: value)
    }
}

struct CardTile: View {
    let card: LoyaltyCardDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "barcode")
                .font(.system(size: 18, weight: .semibold))
            Spacer(minLength: 18)
            Text(card.store)
                .font(.system(size: 18, weight: .bold))
                .lineLimit(1)
            Text(card.statsText)
                .font(.system(size: 11))
                .opacity(0.85)
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
        .background(card.tint.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct CardDisplayView: View {
    let card: LoyaltyCardDTO
    @Environment(\.dismiss) private var dismiss
    @State private var savedBrightness: CGFloat?
    private let api = APIClient()

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Circle().fill(card.tint).frame(width: 14, height: 14)
                Text(card.store).font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Готово") { dismiss() }.font(.system(size: 16, weight: .semibold))
            }
            BarcodeView(code: card.code, symbology: card.symbology)
                .padding(24)
                .frame(maxWidth: .infinity)
                .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            Text(card.statsText).font(.system(size: 14)).foregroundStyle(Theme.ink2)
            Spacer()
        }
        .padding(20)
        .background(Theme.bg)
        .presentationDetents([.medium, .large])
        .onAppear {
            guard let screen else { return }
            savedBrightness = screen.brightness
            screen.brightness = 1
        }
        .onDisappear {
            if let savedBrightness { screen?.brightness = savedBrightness }
        }
        .task { try? await api.cardUsed(id: card.id) }
    }

    private var screen: UIScreen? {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen
    }
}

struct LoyaltyCardTile: View {
    let card: LoyaltyCardDTO
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Circle().fill(card.tint).frame(width: 10, height: 10)
                    Text(card.store).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                }
                BarcodeView(code: card.code, symbology: card.symbology)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(.white, in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showing) { CardDisplayView(card: card) }
    }
}

struct AddCardSheet: View {
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var store = ""
    @State private var code = ""
    @State private var symbology = "ean13"
    @State private var color = Self.palette[0]
    @State private var scanning = false
    @State private var saving = false
    @State private var errorMessage: String?
    private let api = APIClient()

    static let palette = ["#E03131", "#F08C00", "#2F9E44", "#1C7ED6", "#7048E8", "#C2255C", "#495057"]
    static let symbologies = [("ean13", "EAN-13"), ("ean8", "EAN-8"), ("code128", "Code 128"),
                              ("qr", "QR-код"), ("pdf417", "PDF417"), ("aztec", "Aztec")]
    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if canScan {
                        Button { scanning = true } label: {
                            Label("Сканувати штрихкод", systemImage: "barcode.viewfinder")
                                .font(.system(size: 16, weight: .semibold))
                        }
                    }
                    TextField("Магазин, напр. Billa", text: $store)
                    TextField("Номер картки", text: $code)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Тип штрихкоду", selection: $symbology) {
                        ForEach(Self.symbologies, id: \.0) { Text($0.1).tag($0.0) }
                    }
                } footer: {
                    Text("Камера сама визначить тип. Вручну: 13 цифр під смужками — це EAN-13.")
                }
                Section("Колір") {
                    HStack(spacing: 10) {
                        ForEach(Self.palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hexString: hex) ?? .gray)
                                .frame(width: 30, height: 30)
                                .overlay { if hex == color { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) } }
                                .onTapGesture { color = hex }
                        }
                    }
                }
                if !code.isEmpty {
                    Section("Так побачить касир") {
                        BarcodeView(code: code, symbology: symbology)
                            .padding(12)
                            .frame(maxWidth: .infinity)
                            .background(.white, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(Theme.redText) }
                }
            }
            .navigationTitle("Нова картка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") { Task { await save() } }
                        .disabled(store.trimmingCharacters(in: .whitespaces).isEmpty || code.isEmpty || saving)
                }
            }
            .fullScreenCover(isPresented: $scanning) {
                ZStack(alignment: .topTrailing) {
                    BarcodeScanner { payload, kind in
                        code = payload
                        symbology = kind
                        scanning = false
                    }
                    .ignoresSafeArea()
                    Button { scanning = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.5), in: Circle())
                    }
                    .padding(20)
                    .accessibilityLabel("Закрити сканер")
                }
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            try await api.addCard(NewCardDTO(store: store.trimmingCharacters(in: .whitespaces),
                                             code: code, symbology: symbology, color: color))
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct BarcodeScanner: UIViewControllerRepresentable {
    var onFound: (String, String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode()], qualityLevel: .balanced,
                                                recognizesMultipleItems: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onFound: (String, String) -> Void
        private var found = false

        init(onFound: @escaping (String, String) -> Void) { self.onFound = onFound }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for item in addedItems {
                guard !found, case .barcode(let barcode) = item, let payload = barcode.payloadStringValue else { continue }
                found = true
                dataScanner.stopScanning()
                onFound(payload, Self.kind(of: barcode.observation.symbology))
            }
        }

        static func kind(of symbology: VNBarcodeSymbology) -> String {
            switch symbology {
            case .qr, .microQR:     "qr"
            case .ean13:            "ean13"
            case .ean8:             "ean8"
            case .pdf417, .microPDF417: "pdf417"
            case .aztec:            "aztec"
            default:                "code128"
            }
        }
    }
}
