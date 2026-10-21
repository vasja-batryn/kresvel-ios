import SwiftUI
import CoreImage.CIFilterBuiltins

struct BarcodeView: View {
    let code: String
    let symbology: String

    var body: some View {
        if let modules = EAN.modules(for: code, symbology: symbology) {
            VStack(spacing: 4) {
                Canvas { context, size in
                    let quiet = 9
                    let width = size.width / CGFloat(modules.count + quiet * 2)
                    for (i, bar) in modules.enumerated() where bar {
                        let rect = CGRect(x: CGFloat(i + quiet) * width, y: 0, width: width + 0.3, height: size.height)
                        context.fill(Path(rect), with: .color(.black))
                    }
                }
                .frame(height: 110)
                Text(code)
                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                    .tracking(3)
                    .foregroundStyle(.black)
            }
        } else if let image = CoreImageBarcode.image(for: code, symbology: symbology) {
            VStack(spacing: 8) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: isSquare ? 230 : 120)
                Text(code)
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .foregroundStyle(.black)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        } else {
            Text(code).font(.system(size: 22, weight: .bold, design: .monospaced)).foregroundStyle(.black)
        }
    }

    private var isSquare: Bool { symbology == "qr" || symbology == "aztec" }
}

enum CoreImageBarcode {
    static func image(for code: String, symbology: String) -> UIImage? {
        let output: CIImage?
        switch symbology {
        case "qr":
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(code.utf8)
            filter.correctionLevel = "M"
            output = filter.outputImage
        case "pdf417":
            let filter = CIFilter.pdf417BarcodeGenerator()
            filter.message = Data(code.utf8)
            output = filter.outputImage
        case "aztec":
            let filter = CIFilter.aztecCodeGenerator()
            filter.message = Data(code.utf8)
            output = filter.outputImage
        default:
            guard let ascii = code.data(using: .ascii) else { return image(for: code, symbology: "qr") }
            let filter = CIFilter.code128BarcodeGenerator()
            filter.message = ascii
            filter.quietSpace = 10
            output = filter.outputImage
        }
        guard let output else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

nonisolated enum EAN {
    private static let l = ["0001101", "0011001", "0010011", "0111101", "0100011",
                            "0110001", "0101111", "0111011", "0110111", "0001011"]
    private static let r = l.map { String($0.map { $0 == "0" ? "1" : "0" }) }
    private static let g = r.map { String($0.reversed()) }
    private static let parity = ["LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG",
                                 "LGGLLG", "LGGGLG", "LGLGGL", "LGLGLG", "LGGLGL"]

    static func modules(for code: String, symbology: String) -> [Bool]? {
        let digits = code.compactMap(\.wholeNumberValue)
        guard digits.count == code.count else { return nil }
        var bits = "101"
        switch (symbology, digits.count) {
        case ("ean13", 13):
            let pattern = Array(parity[digits[0]])
            for (i, d) in digits[1...6].enumerated() { bits += pattern[i] == "L" ? l[d] : g[d] }
            bits += "01010"
            for d in digits[7...12] { bits += r[d] }
        case ("ean8", 8):
            for d in digits[0...3] { bits += l[d] }
            bits += "01010"
            for d in digits[4...7] { bits += r[d] }
        default:
            return nil
        }
        bits += "101"
        return bits.map { $0 == "1" }
    }
}
