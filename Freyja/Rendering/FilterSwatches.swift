import CoreImage
import UIKit

/// Muestras de la tira de filtros: la misma escena de colores con cada filtro aplicado, para comparar su efecto de un vistazo.
/// Se generan una vez y se guardan.
enum FilterSwatches {
    /// Lado de la muestra en píxeles: cubre de sobra el tamaño en pantalla a 3×.
    private static let pixelSize: CGFloat = 180
    private static let context = CIContext(options: [.name: "FilterSwatches"])
    private static var cache: [CameraFilter: UIImage] = [:]

    static func image(for filter: CameraFilter) -> UIImage {
        if let cached = cache[filter] { return cached }
        var scene = sampleScene
        if let name = filter.coreImageName { scene = scene.applyingFilter(name) }
        let rect = CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize)
        let image = context.createCGImage(scene.cropped(to: rect), from: rect).map { UIImage(cgImage: $0) } ?? UIImage()
        cache[filter] = image
        return image
    }

    /// Cielo cálido sobre un azul frío con un sol: tiene saturación, tonos de piel y sombras, que es lo que cambian los filtros.
    private static var sampleScene: CIImage {
        let size = pixelSize
        let sky = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: size),
            "inputPoint1": CIVector(x: size, y: 0),
            "inputColor0": CIColor(red: 0.96, green: 0.62, blue: 0.42),
            "inputColor1": CIColor(red: 0.16, green: 0.32, blue: 0.52),
        ])?.outputImage ?? CIImage(color: .gray)
        let sun = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: size * 0.68, y: size * 0.7),
            "inputRadius0": size * 0.08,
            "inputRadius1": size * 0.42,
            "inputColor0": CIColor(red: 1, green: 0.93, blue: 0.75, alpha: 1),
            "inputColor1": CIColor(red: 1, green: 0.93, blue: 0.75, alpha: 0),
        ])?.outputImage ?? CIImage.empty()
        let ground = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0),
            "inputPoint1": CIVector(x: 0, y: size * 0.38),
            "inputColor0": CIColor(red: 0.12, green: 0.2, blue: 0.14, alpha: 1),
            "inputColor1": CIColor(red: 0.3, green: 0.45, blue: 0.28, alpha: 0),
        ])?.outputImage ?? CIImage.empty()
        return ground.composited(over: sun.composited(over: sky))
    }
}
