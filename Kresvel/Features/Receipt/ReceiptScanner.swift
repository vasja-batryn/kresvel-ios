import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ReceiptScannerModifier: ViewModifier {
    @Binding var isPresented: Bool
    var api: APIClient?
    var onSaved: (Int) -> Void
    var onManual: () -> Void

    @State private var isCameraOpen = false
    @State private var isPhotoPickerOpen = false
    @State private var isFileImporterOpen = false
    @State private var photoItem: PhotosPickerItem?
    @State private var scanned: ReceiptInput?
    @State private var input: ReceiptInput?
    @State private var next: NextStep?
    @State private var errorMessage: String?

    private enum NextStep { case retake, manual }

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Додати чек", isPresented: $isPresented, titleVisibility: .visible) {
                if DocumentScanner.isSupported {
                    Button("Сфотографувати") { isCameraOpen = true }
                }
                Button("Вибрати з фото") { isPhotoPickerOpen = true }
                Button("Вибрати PDF") { isFileImporterOpen = true }
                Button("Скасувати", role: .cancel) {}
            }
            .fullScreenCover(isPresented: $isCameraOpen, onDismiss: showScanned) {
                DocumentScanner(onFinish: { pages in
                    scanned = ReceiptFile.fromImages(pages)
                    isCameraOpen = false
                }, onCancel: {
                    isCameraOpen = false
                })
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $isPhotoPickerOpen, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                photoItem = nil
                Task { await loadPhoto(item) }
            }
            .fileImporter(isPresented: $isFileImporterOpen, allowedContentTypes: [.pdf]) { result in
                guard case .success(let url) = result else { return }
                do {
                    input = try ReceiptFile.fromPDF(at: url)
                } catch {
                    errorMessage = "Не вдалося відкрити PDF: \(error.localizedDescription)"
                }
            }
            .fullScreenCover(item: $input, onDismiss: runNextStep) { input in
                ReceiptFlowView(input: input, api: api, onSaved: onSaved,
                                onRetake: { next = .retake }, onManual: { next = .manual })
            }
            .alert("Ой", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
    }

    private func showScanned() {
        guard let scanned else { return }
        self.scanned = nil
        input = scanned
    }

    private func runNextStep() {
        switch next {
        case .retake:
            if DocumentScanner.isSupported { isCameraOpen = true } else { isPresented = true }
        case .manual:
            onManual()
        case nil:
            break
        }
        next = nil
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let ready = ReceiptFile.fromImages([image]) else {
            errorMessage = "Не вдалося відкрити це фото."
            return
        }
        input = ready
    }
}

extension View {
    func receiptScanner(isPresented: Binding<Bool>, api: APIClient?,
                        onSaved: @escaping (Int) -> Void, onManual: @escaping () -> Void) -> some View {
        modifier(ReceiptScannerModifier(isPresented: isPresented, api: api, onSaved: onSaved, onManual: onManual))
    }
}
