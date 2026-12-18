import CoreImage
import Foundation
import Testing
@testable import Freyja

/// Imágenes de `FreyjaTests/Fixtures`, que copia el generador desde los .pxd.
enum Fixture {
    private final class BundleToken {}

    static func image(named name: String, extension fileExtension: String) throws -> CIImage {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: name, withExtension: fileExtension), "Falta \(name).\(fileExtension)")
        return try #require(CIImage(contentsOf: url))
    }
}

/// Zona del lienzo, en puntos de diseño, con su error RMS máximo en niveles de 8 bits.
struct FidelityRegion {
    let name: String
    let designRect: CGRect
    let limit255: Double
}

/// Compara dos renders región por región y registra un fallo por cada región que supere su límite.
func expectRegionsMatch(_ regions: [FidelityRegion], rendered: CIImage, reference: CIImage, space: DesignSpace, context: CIContext,
                        sourceLocation: SourceLocation = #_sourceLocation) {
    let renderedBitmap = SRGBBitmap(image: rendered, extent: space.pixelExtent, context: context)
    let referenceBitmap = SRGBBitmap(image: reference, extent: space.pixelExtent, context: context)
    let scale = space.pixelsPerPoint
    for region in regions {
        // El mapa de bits tiene la fila 0 arriba, igual que los puntos de diseño: no hay que invertir y
        let pixelRect = CGRect(x: region.designRect.minX * scale, y: region.designRect.minY * scale,
                               width: region.designRect.width * scale, height: region.designRect.height * scale)
        let rms = renderedBitmap.rootMeanSquareError255(against: referenceBitmap, in: pixelRect)
        #expect(rms <= region.limit255, "\(region.name): \(rms)/255 (límite \(region.limit255))", sourceLocation: sourceLocation)
    }
}

/// Píxeles RGBA de 8 bits en sRGB, fila 0 arriba.
struct SRGBBitmap {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    init(image: CIImage, extent: CGRect, context: CIContext) {
        let pixelWidth = Int(extent.width)
        let pixelHeight = Int(extent.height)
        var buffer = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        buffer.withUnsafeMutableBytes { raw in
            context.render(image, toBitmap: raw.baseAddress!, rowBytes: pixelWidth * 4, bounds: extent, format: .RGBA8, colorSpace: colorSpace)
        }
        width = pixelWidth
        height = pixelHeight
        bytes = buffer
    }

    func rootMeanSquareError255(against other: SRGBBitmap, in rect: CGRect) -> Double {
        let minX = max(Int(rect.minX), 0), maxX = min(Int(rect.maxX), width)
        let minY = max(Int(rect.minY), 0), maxY = min(Int(rect.maxY), height)
        var sum = 0.0, count = 0
        for y in minY..<maxY {
            for x in minX..<maxX {
                let offset = (y * width + x) * 4
                for channel in 0..<3 {
                    let difference = Double(bytes[offset + channel]) - Double(other.bytes[offset + channel])
                    sum += difference * difference
                    count += 1
                }
            }
        }
        return count > 0 ? (sum / Double(count)).squareRoot() : 0
    }
}
