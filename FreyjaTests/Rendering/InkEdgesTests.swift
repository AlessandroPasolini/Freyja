import CoreGraphics
import Testing
import UIKit
@testable import Freyja

/// La búsqueda de bordes de la tinta con parada temprana da exactamente lo mismo que el algoritmo anterior, que
/// calculaba el máximo de todas las columnas y filas.
@Suite("Caja de la tinta de los símbolos")
struct InkEdgesTests {
    /// El algoritmo anterior, tal cual: perfiles completos de máximo por columna y por fila.
    private static func referenceEdges(alpha: [UInt8], width: Int, height: Int) -> InkEdges? {
        var columnPeak = [CGFloat](repeating: 0, count: width), rowPeak = [CGFloat](repeating: 0, count: height)
        for row in 0..<height {
            for column in 0..<width {
                let value = CGFloat(alpha[row * width + column]) / 255
                if value > columnPeak[column] { columnPeak[column] = value }
                if value > rowPeak[row] { rowPeak[row] = value }
            }
        }
        func edges(of profile: [CGFloat]) -> (CGFloat, CGFloat)? {
            guard let first = profile.firstIndex(where: { $0 >= 0.5 }), let last = profile.lastIndex(where: { $0 >= 0.5 }) else { return nil }
            let outerFirst = first > 0 ? profile[first - 1] : 0
            let outerLast = last < profile.count - 1 ? profile[last + 1] : 0
            return (CGFloat(first) - outerFirst, CGFloat(last + 1) + outerLast)
        }
        guard let (minX, maxX) = edges(of: columnPeak), let (minY, maxY) = edges(of: rowPeak) else { return nil }
        return InkEdges(minX: minX, maxX: maxX, minY: minY, maxY: maxY)
    }

    private static func edges(alpha: [UInt8], width: Int, height: Int) -> InkEdges? {
        alpha.withUnsafeBufferPointer { InkEdges(alpha: $0, width: width, height: height) }
    }

    /// El mapa de alfa a 8× de un símbolo, dibujado igual que en `NativeGlyphDrawing.inkRect`.
    private static func symbolAlpha(_ name: String, weight: UIImage.SymbolWeight) throws -> (alpha: [UInt8], width: Int, height: Int) {
        let configuration = UIImage.SymbolConfiguration(pointSize: 100, weight: weight, scale: .medium)
            .applying(UIImage.SymbolConfiguration.preferringMonochrome())
        let symbol = try #require(UIImage(systemName: name, withConfiguration: configuration), "SF Symbol \(name)")
        let image = symbol.withTintColor(.white, renderingMode: .alwaysOriginal)
        let width = Int(ceil(image.size.width * 8)), height = Int(ceil(image.size.height * 8))
        var alpha = [UInt8](repeating: 0, count: width * height)
        alpha.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: CGFloat(width) / image.size.width, y: -CGFloat(height) / image.size.height)
            UIGraphicsPushContext(context)
            image.draw(in: CGRect(origin: .zero, size: image.size))
            UIGraphicsPopContext()
        }
        return (alpha, width, height)
    }

    @MainActor
    @Test(arguments: ["camera.aperture.closed", "sun.dust.fill", "scope", "swirl.circle.righthalf.filled",
                      "circle.lefthalf.filled.righthalf.striped.horizontal", "camera.macro", "camera.macro.slash",
                      "sun.max.trianglebadge.exclamationmark", "livephoto.slash", "bolt.fill", "camera.filters"])
    func symbolsGiveTheSameBoxAsTheFullProfiles(name: String) throws {
        for weight in [UIImage.SymbolWeight.regular, .medium, .semibold] {
            let (alpha, width, height) = try Self.symbolAlpha(name, weight: weight)
            let expected = try #require(Self.referenceEdges(alpha: alpha, width: width, height: height))
            #expect(Self.edges(alpha: alpha, width: width, height: height) == expected, "\(name) \(weight)")
        }
    }

    @Test func syntheticMapsGiveTheSameBoxAsTheFullProfiles() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let width = Int.random(in: 1...40, using: &generator), height = Int.random(in: 1...40, using: &generator)
            // Fondo con ruido por debajo y alrededor del umbral, y alguna mancha opaca
            var alpha = (0..<(width * height)).map { _ in UInt8.random(in: 0...140, using: &generator) }
            if Bool.random(using: &generator) { alpha = alpha.map { $0 > 120 ? 0 : $0 } }
            for _ in 0..<Int.random(in: 0...3, using: &generator) {
                alpha[Int.random(in: 0..<alpha.count, using: &generator)] = .random(in: 120...255, using: &generator)
            }
            #expect(Self.edges(alpha: alpha, width: width, height: height) == Self.referenceEdges(alpha: alpha, width: width, height: height),
                    "\(width)×\(height): \(alpha)")
        }
    }

    @Test func thresholdIsHalfOpacity() {
        // 127/255 < 0,5 ≤ 128/255
        #expect(Self.edges(alpha: [0, 127, 0], width: 3, height: 1) == nil)
        #expect(Self.edges(alpha: [0, 128, 0], width: 3, height: 1) == Self.referenceEdges(alpha: [0, 128, 0], width: 3, height: 1))
    }
}
