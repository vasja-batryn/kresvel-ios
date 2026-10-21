import UIKit
import PDFKit

struct ReceiptInput: Identifiable {
    let id = UUID()
    let data: Data
    let filename: String
    let mimeType: String
    let preview: UIImage?

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }
}

enum ReceiptFile {
    static let maxSide: CGFloat = 2000

    static func fromImages(_ images: [UIImage]) -> ReceiptInput? {
        let scaled = images.map { downscale($0) }
        guard let first = scaled.first else { return nil }
        if scaled.count == 1 {
            guard let jpeg = first.jpegData(compressionQuality: 0.8) else { return nil }
            return ReceiptInput(data: jpeg, filename: "receipt.jpg", mimeType: "image/jpeg", preview: first)
        }
        return ReceiptInput(data: pdf(from: scaled), filename: "receipt.pdf",
                            mimeType: "application/pdf", preview: first)
    }

    static func fromPDF(at url: URL) throws -> ReceiptInput {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let preview = PDFDocument(data: data)?.page(at: 0)?.thumbnail(of: CGSize(width: 600, height: 900), for: .mediaBox)
        return ReceiptInput(data: data, filename: url.lastPathComponent, mimeType: "application/pdf", preview: preview)
    }

    private static func downscale(_ image: UIImage) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image }
        let factor = maxSide / longest
        let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func pdf(from images: [UIImage]) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: images[0].size))
        return renderer.pdfData { context in
            for image in images {
                let bounds = CGRect(origin: .zero, size: image.size)
                context.beginPage(withBounds: bounds, pageInfo: [:])
                image.draw(in: bounds)
            }
        }
    }
}
