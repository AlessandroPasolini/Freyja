import CoreImage
import Foundation
import simd

nonisolated enum CompositeKernels {
    private static let metalLibrary: Data = {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib"),
              let data = try? Data(contentsOf: url) else {
            preconditionFailure("Falta default.metallib: el target debe enlazar los kernels con MTLLINKER_FLAGS = -framework CoreImage.")
        }
        return data
    }()

    private static func loadColorKernel(_ functionName: String) -> CIColorKernel {
        do {
            return try CIColorKernel(functionName: functionName, fromMetalLibraryData: metalLibrary)
        } catch {
            preconditionFailure("No se pudo cargar el kernel \(functionName): \(error)")
        }
    }

    private static let blendLayerKernel = loadColorKernel("blendLayer")
    private static let scalePremultipliedKernel = loadColorKernel("scalePremultiplied")
    private static let bloomMaxKernel = loadColorKernel("bloomMax")
    private static let sourceOverKernel = loadColorKernel("sourceOver")
    private static let mixByCoverageKernel = loadColorKernel("mixByCoverage")
    private static let multiplyByInverseCoverageKernel = loadColorKernel("multiplyByInverseCoverage")
    private static let frostedCompositeKernel = loadColorKernel("frostedComposite")
    private static let domeLightKernel = loadColorKernel("domeLight")
    private static let scrimDarkenKernel = loadColorKernel("scrimDarken")
    private static let tiltShiftMaskKernel = loadColorKernel("tiltShiftMask")
    private static let variableBlurStepKernel = loadColorKernel("variableBlurStep")
    private static let multiplyByTintMaskedKernel = loadColorKernel("multiplyByTintMasked")
    private static let maskByCoverageKernel = loadColorKernel("maskByCoverage")
    private static let applyMaskDensityKernel = loadColorKernel("applyMaskDensity")
    private static let settingsPanelKernel = loadColorKernel("settingsPanel")

    private static func run(_ kernel: CIColorKernel, extent: CGRect, _ arguments: [Any]) -> CIImage {
        guard let output = kernel.apply(extent: extent, arguments: arguments) else {
            preconditionFailure("El kernel no produjo imagen")
        }
        return output
    }

    static func blendLayer(base: CIImage, layer: CIImage, mode: BlendMode, opacity: CGFloat) -> CIImage {
        run(blendLayerKernel, extent: base.extent, [base, layer, Float(opacity), Float(mode.rawValue)])
    }

    static func scalePremultiplied(_ image: CIImage, red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) -> CIImage {
        run(scalePremultipliedKernel, extent: image.extent, [image, CIVector(x: red, y: green, z: blue, w: alpha)])
    }

    static func scaleOpacity(_ image: CIImage, by factor: CGFloat) -> CIImage {
        factor >= 0.9999 ? image : scalePremultiplied(image, red: factor, green: factor, blue: factor, alpha: factor)
    }

    /// Multiplica el color premultiplicado por (1 − fracción) sin tocar el alfa: la capa se ve más oscura, no más transparente.
    static func darken(_ image: CIImage, by fraction: CGFloat) -> CIImage {
        guard fraction > 0.0001 else { return image }
        let keep = 1 - min(fraction, 1)
        return scalePremultiplied(image, red: keep, green: keep, blue: keep, alpha: 1)
    }

    static func bloomMax(_ image: CIImage, blurred: CIImage, intensity: CGFloat) -> CIImage {
        run(bloomMaxKernel, extent: image.extent.union(blurred.extent), [image, blurred, Float(intensity)])
    }

    static func sourceOver(base: CIImage, layer: CIImage, extent: CGRect? = nil) -> CIImage {
        run(sourceOverKernel, extent: extent ?? base.extent, [base, layer])
    }

    static func mixByCoverage(below: CIImage, above: CIImage, coverage: CIImage, scale: CGFloat = 1) -> CIImage {
        run(mixByCoverageKernel, extent: below.extent, [below, above, coverage, Float(scale)])
    }

    static func multiplyByInverseCoverage(_ accumulator: CIImage, coverage: CIImage, scale: CGFloat) -> CIImage {
        run(multiplyByInverseCoverageKernel, extent: accumulator.extent, [accumulator, coverage, Float(scale)])
    }

    static func frostedComposite(background: CIImage, frosted: CIImage, opaqueKeep: CIImage, clipKeep: CIImage, extent: CGRect) -> CIImage {
        run(frostedCompositeKernel, extent: extent, [background, frosted, opaqueKeep, clipKeep])
    }

    static func domeLight(base: CIImage, blurred: CIImage, mask: CIImage, exposureEV: CGFloat, spotlight: SpotlightToken, space: DesignSpace) -> CIImage {
        let direction = simd_normalize(spotlight.target - spotlight.light)
        return run(domeLightKernel, extent: base.extent, [
            base, blurred, mask,
            Float(pow(2.0, Double(exposureEV))),
            CIVector(x: spotlight.light.x, y: spotlight.light.y, z: spotlight.light.z),
            CIVector(x: direction.x, y: direction.y, z: direction.z),
            Float(spotlight.concentration), Float(spotlight.gain),
            space.pointsPerPixel, space.canvasHeightPoints,
        ])
    }

    static func scrimDarken(_ image: CIImage, coverage: CIImage, recipe: ScrimRecipe, bounds: CGRect, space: DesignSpace) -> CIImage {
        run(scrimDarkenKernel, extent: image.extent, [
            image, coverage,
            Float(bounds.minY), Float(bounds.height), Float(recipe.opacity), Float(recipe.smoothness),
            Float(recipe.opaqueEdge == .top ? 1 : 0),
            space.pointsPerPixel, space.canvasHeightPoints,
        ])
    }

    static func tiltShiftMask(_ token: TiltShiftToken, extent: CGRect, space: DesignSpace) -> CIImage {
        let angle = Double(token.angle)
        return run(tiltShiftMaskKernel, extent: extent, [
            CIVector(x: token.center.x, y: token.center.y),
            Float(token.focusSize), Float(token.transition),
            Float(token.kind == .radial ? 1 : 0),
            CIVector(x: CGFloat(-sin(angle)), y: CGFloat(-cos(angle))),
            space.pointsPerPixel, space.canvasHeightPoints,
        ])
    }

    static func variableBlurStep(accumulator: CIImage, level: CIImage, mask: CIImage, levelIndex: Int, levelCount: Int) -> CIImage {
        run(variableBlurStepKernel, extent: level.extent.union(accumulator.extent),
            [accumulator, level, mask, Float(levelIndex), Float(levelCount)])
    }

    static func multiplyByTintMasked(_ image: CIImage, tint: CIImage, mask: CIImage) -> CIImage {
        run(multiplyByTintMaskedKernel, extent: image.extent, [image, tint, mask])
    }

    static func maskByCoverage(_ image: CIImage, coverage: CIImage) -> CIImage {
        run(maskByCoverageKernel, extent: image.extent, [image, coverage])
    }

    static func applyMaskDensity(_ image: CIImage, coverage: CIImage, density: Double) -> CIImage {
        run(applyMaskDensityKernel, extent: image.extent, [image, coverage, Float(density)])
    }

    /// `coverage` ya va desplazada con la hoja; `sheetOffsetY` desplaza igual los campos medidos.
    static func settingsPanel(_ base: CIImage, coverage: CIImage, opacity: CGFloat, recipe: SettingsPanelRecipe,
                              placement: SettingsPanelPlacement, space: DesignSpace) -> CIImage {
        precondition(recipe.columns == 3 && recipe.rows == 4, "El kernel settingsPanel está escrito para una rejilla de 3 × 4")
        let bounds = CameraShapes[recipe.shape].bounds
        let row = { (values: [Double], index: Int) in
            CIVector(x: values[index * 3], y: values[index * 3 + 1], z: values[index * 3 + 2])
        }
        return run(settingsPanelKernel, extent: base.extent, [
            base, coverage, Float(opacity),
            CIVector(x: bounds.minX, y: bounds.minY, z: bounds.width, w: bounds.height),
            row(recipe.offset, 0), row(recipe.offset, 1), row(recipe.offset, 2), row(recipe.offset, 3),
            row(recipe.gain, 0), row(recipe.gain, 1), row(recipe.gain, 2), row(recipe.gain, 3),
            CIVector(x: placement.anchor.x, y: placement.anchor.y, z: placement.scale, w: CGFloat(placement.offsetY)),
            space.pointsPerPixel, space.canvasHeightPoints,
        ])
    }
}

/// Dónde está la hoja de ajustes respecto a su sitio: primero baja `offsetY` puntos (arrastre) y después se escala
/// `scale` alrededor de `anchor` (al abrirse y cerrarse). Los campos del panel se muestrean en el sitio de la hoja abierta.
nonisolated struct SettingsPanelPlacement: Sendable {
    let anchor: CGPoint
    let scale: CGFloat
    let offsetY: Double
}
