import CoreImage
import Foundation

/// Construye y hornea (render único a bitmap) las capas estáticas: forma × color × cadena de efectos.
// @unchecked: sin estado mutable; CIContext admite renders desde varios hilos a la vez.
nonisolated final class LayerImageFactory: @unchecked Sendable {
    /// Niveles uniformes de sigma para el desenfoque variable del tilt-shift.
    static let variableBlurLevelCount = 8

    let space: DesignSpace
    let rasterizer: ShapeRasterizer
    private let context: CIContext

    init(space: DesignSpace, rasterizer: ShapeRasterizer, context: CIContext) {
        self.space = space
        self.rasterizer = rasterizer
        self.context = context
    }

    func tintedCoverage(_ tag: ShapeTag, color: RGBA, coverage: CIImage? = nil) -> CIImage {
        CompositeKernels.scalePremultiplied(coverage ?? rasterizer.coverage(tag),
                                            red: color.red * color.alpha, green: color.green * color.alpha,
                                            blue: color.blue * color.alpha, alpha: color.alpha)
    }

    /// `coverage` sustituye a la de la forma del token (un símbolo de la app en el sitio de un icono del documento).
    func styledLayerImage(_ token: StyledLayerToken, coverage: CIImage? = nil) -> CIImage {
        var image = tintedCoverage(token.shape, color: token.color, coverage: coverage)
        for effect in token.effects {
            image = apply(effect, to: image, shape: token.shape, color: token.color)
        }
        return image
    }

    /// Sombras (distancia 0) + relleno, aplanados en una sola imagen premultiplicada.
    func flattenedNormalLayer(_ token: StyledLayerToken, coverage replacement: CIImage? = nil) -> CIImage {
        let coverage = replacement ?? rasterizer.coverage(token.shape)
        var flattened: CIImage?
        for shadow in token.shadows {
            let sigmaPixels = Double(shadow.sigma * space.pixelsPerPoint)
            let blurred = gaussianBlur(coverage, sigmaPixels: sigmaPixels)
            let alpha = shadow.opacity * shadow.color.alpha
            let shadowImage = CompositeKernels.scalePremultiplied(blurred,
                                                                  red: shadow.color.red * alpha, green: shadow.color.green * alpha,
                                                                  blue: shadow.color.blue * alpha, alpha: alpha)
            flattened = flattened.map { sourceOverFinite(base: $0, layer: shadowImage) } ?? shadowImage
        }
        let fill = CompositeKernels.scalePremultiplied(styledLayerImage(token, coverage: replacement),
                                                       red: token.opacity, green: token.opacity, blue: token.opacity, alpha: token.opacity)
        return flattened.map { sourceOverFinite(base: $0, layer: fill) } ?? fill
    }

    func apply(_ effects: [EffectToken], to image: CIImage) -> CIImage {
        effects.reduce(image) { partial, effect in apply(effect, to: partial, shape: nil, color: nil) }
    }

    private func apply(_ effect: EffectToken, to image: CIImage, shape: ShapeTag?, color: RGBA?) -> CIImage {
        let scale = space.pixelsPerPoint
        switch effect {
        case .bloom(let sigma, let intensity):
            let blurred = gaussianBlur(image, sigmaPixels: Double(sigma * scale))
            return CompositeKernels.bloomMax(image, blurred: blurred, intensity: intensity)
        case .tiltShift(let token):
            return variableBlur(image, token: token)
        case .exposure(let ev):
            let factor = CGFloat(pow(2.0, Double(ev)))
            return CompositeKernels.scalePremultiplied(image, red: factor, green: factor, blue: factor, alpha: 1)
        case .gaussianBlur(let sigma):
            return gaussianBlur(image, sigmaPixels: Double(sigma * scale))
        case .bokehDisc(let radius, let ringAmount, let ringSize):
            guard let shape, let color else { preconditionFailure("bokehDisc solo se aplica a capas de forma") }
            return BokehDiscHalo.image(circle: CameraShapes[shape].bounds, color: color, kernelRadiusPoints: radius,
                                       ringAmount: ringAmount, ringSize: ringSize, space: space)
        }
    }

    func gaussianBlur(_ image: CIImage, sigmaPixels: Double) -> CIImage {
        guard sigmaPixels > 0.05 else { return image }
        let margin = CGFloat(ceil(sigmaPixels * 3.5)) + 2
        return image.applyingGaussianBlur(sigma: sigmaPixels).cropped(to: image.extent.insetBy(dx: -margin, dy: -margin))
    }

    /// Desenfoque de sigma variable: mezcla lineal por tramos entre niveles gaussianos uniformes según la máscara.
    func variableBlur(_ image: CIImage, token: TiltShiftToken) -> CIImage {
        let levelCount = Self.variableBlurLevelCount
        let maxSigmaPixels = Double(token.maxSigma * space.pixelsPerPoint)
        let levels = (0...levelCount).map { index in
            gaussianBlur(image, sigmaPixels: maxSigmaPixels * Double(index) / Double(levelCount))
        }
        let extent = levels.reduce(CGRect.null) { $0.union($1.extent) }
        let mask = CompositeKernels.tiltShiftMask(token, extent: extent, space: space)
        var accumulator = levels[0]
        for index in 1...levelCount {
            accumulator = CompositeKernels.variableBlurStep(accumulator: accumulator, level: levels[index], mask: mask,
                                                            levelIndex: index, levelCount: levelCount)
        }
        return accumulator.cropped(to: extent)
    }

    private func sourceOverFinite(base: CIImage, layer: CIImage) -> CIImage {
        CompositeKernels.sourceOver(base: base, layer: layer, extent: base.extent.union(layer.extent))
    }

    /// Render único a un bitmap RGBAh sin gestión de color: deja de recalcularse en cada fotograma.
    func bake(_ image: CIImage) -> CIImage {
        let extent = image.extent.integral
        precondition(!extent.isInfinite && !extent.isEmpty, "Solo se hornean imágenes finitas")
        let width = Int(extent.width), height = Int(extent.height)
        let bytesPerRow = width * 8
        var data = Data(count: bytesPerRow * height)
        RenderSignposts.interval("Hornear capa") {
            data.withUnsafeMutableBytes { buffer in
                guard let baseAddress = buffer.baseAddress else { return }
                context.render(image, toBitmap: baseAddress, rowBytes: bytesPerRow, bounds: extent, format: .RGBAh, colorSpace: nil)
            }
        }
        return CIImage(bitmapData: data, bytesPerRow: bytesPerRow, size: CGSize(width: width, height: height), format: .RGBAh, colorSpace: nil)
            .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
    }
}

/// Halo bokeh de un círculo: convolución exacta con un disco antialias + anillo, calculada por perfil radial.
nonisolated enum BokehDiscHalo {
    static func image(circle bounds: CGRect, color: RGBA, kernelRadiusPoints: CGFloat, ringAmount: CGFloat, ringSize: CGFloat,
                      space: DesignSpace) -> CIImage {
        precondition(abs(bounds.width - bounds.height) < 0.01, "bokehDisc está calibrado para formas circulares")
        let scale = Double(space.pixelsPerPoint)
        let circleRadius = Double(bounds.width) / 2 * scale
        let kernelRadius = Double(kernelRadiusPoints) * scale
        let kernel = discRingKernel(radius: kernelRadius, ringAmount: Double(ringAmount), ringSize: Double(ringSize))

        // Perfil radial con paso de 1/4 de píxel: suma ponderada de la cobertura antialias del círculo desplazado
        let profileStep = 0.25
        let profileLength = Int(ceil((circleRadius + kernelRadius + 3) / profileStep)) + 2
        var profile = [Double](repeating: 0, count: profileLength)
        for index in 0..<profileLength {
            let rho = Double(index) * profileStep
            var accumulated = 0.0
            for sample in kernel {
                let distance = hypot(rho - sample.offsetX, sample.offsetY)
                accumulated += sample.weight * min(max(circleRadius + 0.5 - distance, 0), 1)
            }
            profile[index] = accumulated
        }

        let center = space.pixelPoint(fromDesign: CGPoint(x: bounds.midX, y: bounds.midY))
        let halfSize = CGFloat(circleRadius + kernelRadius + 3)
        let pixelRect = CGRect(x: center.x - halfSize, y: center.y - halfSize, width: halfSize * 2, height: halfSize * 2)
        let alpha = Float(color.alpha)
        let premultipliedColor = SIMD4<Float>(Float(color.red) * alpha, Float(color.green) * alpha, Float(color.blue) * alpha, alpha)
        return FieldImage.make(pixelRect: pixelRect, space: space) { designPoint in
            let pixel = space.pixelPoint(fromDesign: designPoint)
            let position = Double(hypot(pixel.x - center.x, pixel.y - center.y)) / profileStep
            let lower = Int(position)
            guard lower + 1 < profile.count else { return .zero }
            let fraction = position - Double(lower)
            let coverage = Float(profile[lower] * (1 - fraction) + profile[lower + 1] * fraction)
            return premultipliedColor * coverage
        }
    }

    private struct KernelSample {
        let offsetX: Double
        let offsetY: Double
        let weight: Double
    }

    private static func discRingKernel(radius: Double, ringAmount: Double, ringSize: Double) -> [KernelSample] {
        let extent = Int(ceil(radius)) + 2
        let ringInnerRadius = radius * (1 - ringSize)
        var samples: [KernelSample] = []
        var total = 0.0
        for y in -extent...extent {
            for x in -extent...extent {
                let distance = hypot(Double(x), Double(y))
                let disc = min(max(radius + 0.5 - distance, 0), 1)
                guard disc > 0 else { continue }
                let ring = min(max(distance - ringInnerRadius + 0.5, 0), 1) * disc
                let weight = disc + ringAmount * ring
                samples.append(KernelSample(offsetX: Double(x), offsetY: Double(y), weight: weight))
                total += weight
            }
        }
        return samples.map { KernelSample(offsetX: $0.offsetX, offsetY: $0.offsetY, weight: $0.weight / total) }
    }
}
