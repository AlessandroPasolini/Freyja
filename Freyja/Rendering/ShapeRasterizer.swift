import CoreGraphics
import CoreImage
import Foundation

/// Cobertura antialias de cada forma como imagen blanca premultiplicada (rgb = a = cobertura), sin gestión de color.
/// Lo usan el hilo de render y la cola de horneado a la vez.
// @unchecked: las cachés solo se leen y escriben con `lock`; el rasterizado no comparte estado entre llamadas.
nonisolated final class ShapeRasterizer: @unchecked Sendable {
    let space: DesignSpace
    private let lock = NSLock()
    private var coverageCache: [ShapeTag: CIImage] = [:]
    private var symbolCoverageCache: [String: CIImage] = [:]
    private var textCoverageCache: [String: (image: CIImage, length: CGFloat)] = [:]
    private var pathCoverageCache: [String: CIImage] = [:]

    init(space: DesignSpace) {
        self.space = space
    }

    func coverage(_ tag: ShapeTag) -> CIImage {
        if let cached = lock.withLock({ coverageCache[tag] }) { return cached }
        let token = CameraShapes[tag]
        let image = rasterize("\(tag)", bounds: token.bounds, strokeWidth: token.kind.strokeWidth) { context in
            if let glyph = token.nativeGlyph {
                // El trazado del documento es un glifo aplanado: se dibuja el nativo en su misma caja
                NativeGlyphDrawing.draw(glyph, in: token.bounds, context: context)
            } else {
                context.addPath(token.path)
                switch token.kind {
                case .fill:
                    context.fillPath(using: .winding)
                case .stroke(let lineWidth, let lineCap):
                    context.setLineWidth(lineWidth)
                    context.setLineCap(lineCap)
                    context.strokePath()
                }
            }
        }
        lock.withLock { coverageCache[tag] = image }
        return image
    }

    /// Cobertura de un símbolo de la app en el sitio de un icono del documento, al mismo cuerpo que el símbolo original.
    /// Los símbolos de la app se dibujan para el teléfono en vertical y se hornean girados como los del documento.
    /// `quarterTurnsClockwise`: por omisión, el giro de los iconos de la pantalla principal; la hoja de ajustes no gira.
    func coverage(_ tag: ShapeTag, appSymbol name: String,
                  quarterTurnsClockwise: Int = Int((CameraMotionTokens.documentIconRotationDegrees / 90).rounded())) -> CIImage {
        let turns = quarterTurnsClockwise
        let key = "\(tag.rawValue)|\(name)|\(turns)"
        if let cached = lock.withLock({ symbolCoverageCache[key] }) { return cached }
        let token = CameraShapes[tag]
        guard let documentGlyph = token.nativeGlyph else { preconditionFailure("\(tag) no es un icono con glifo nativo") }
        // Una variante puede ser más ancha que el glifo del documento: se deja margen alrededor de su caja
        let margin = max(token.bounds.width, token.bounds.height) * 0.5
        let image = rasterize("\(tag)", bounds: token.bounds.insetBy(dx: -margin, dy: -margin), strokeWidth: nil) { context in
            NativeGlyphDrawing.drawSymbol(named: name, weight: CameraMotionTokens.appSymbolWeight, quarterTurnsClockwise: turns,
                                          sizedLike: documentGlyph, in: token.bounds, context: context)
        }
        lock.withLock { symbolCoverageCache[key] = image }
        return image
    }

    /// Cobertura de un texto de la app en el sitio de una forma del documento, centrado a lo ancho.
    /// - Por omisión la altura de mayúscula es el alto de la caja y la línea base su borde inferior, como un texto del
    ///   documento. Con `capHeight`, la mayúscula mide eso y queda centrada a lo alto en la caja (un texto en el sitio de un glifo).
    /// - `maxWidth`: si el texto no cabe, se reduce su cuerpo hasta que quepa.
    func coverage(_ tag: ShapeTag, appText string: String, capHeight requestedCapHeight: CGFloat? = nil,
                  weight: GlyphWeight = .regular, tracking: CGFloat = 0, maxWidth: CGFloat = .infinity) -> CIImage {
        let key = "app|\(tag.rawValue)|\(string)|\(requestedCapHeight ?? -1)|\(weight.rawValue)|\(tracking)|\(maxWidth)"
        if let cached = lock.withLock({ textCoverageCache[key] }) { return cached.image }
        let bounds = CameraShapes[tag].bounds
        var capHeight = requestedCapHeight ?? bounds.height
        var outline = NativeGlyphDrawing.textOutline(string, capHeight: capHeight, weight: weight, tracking: tracking)
        let naturalWidth = outline.boundingBoxOfPath.width
        if naturalWidth > maxWidth {
            capHeight *= maxWidth / naturalWidth
            outline = NativeGlyphDrawing.textOutline(string, capHeight: capHeight, weight: weight, tracking: tracking)
        }
        let ink = outline.boundingBoxOfPath
        // De CoreText (y hacia arriba, línea base en 0) al diseño (y hacia abajo): línea base en el borde inferior de la
        // caja o, si se pidió una altura, con la mayúscula centrada a lo alto
        let baseline = requestedCapHeight == nil ? bounds.maxY : bounds.midY + capHeight / 2
        let place = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: bounds.midX - ink.midX, ty: baseline)
        let placed = CGMutablePath()
        placed.addPath(outline, transform: place)
        let image = rasterize("texto \(string)", bounds: placed.boundingBoxOfPath, strokeWidth: nil) { context in
            context.addPath(placed)
            context.fillPath(using: .winding)
        }
        lock.withLock { textCoverageCache[key] = (image, ink.width) }
        return image
    }

    /// Cobertura de un texto de la escala del zoom, escrito a lo largo del radio y girado un cuarto de vuelta en sentido
    /// horario, como en la referencia: se lee hacia abajo con la parte de arriba de las letras a la derecha. Empieza en el
    /// origen de píxeles y baja, centrado a lo ancho en la altura de mayúscula. `length` es lo que ocupa, en puntos de diseño.
    func radialTextCoverage(_ string: String, capHeight: CGFloat) -> (image: CIImage, length: CGFloat) {
        let key = "\(string)|\(capHeight)"
        if let cached = lock.withLock({ textCoverageCache[key] }) { return cached }
        let outline = NativeGlyphDrawing.textOutline(string, capHeight: capHeight)
        let ink = outline.boundingBoxOfPath
        // De la línea de CoreText (u a lo largo, v hacia arriba) al diseño (y hacia abajo): u → y, v → x
        let turn = CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: -capHeight / 2, ty: -ink.minX)
        let placed = CGMutablePath()
        placed.addPath(outline, transform: turn)
        let image = rasterize("texto \(string)", bounds: placed.boundingBoxOfPath, strokeWidth: nil) { context in
            context.addPath(placed)
            context.fillPath(using: .winding)
        }
        // El punto de diseño (0, 0) está en el borde superior del lienzo: se lleva al origen de píxeles
        let result = (image.transformed(by: CGAffineTransform(translationX: 0, y: -space.pixelExtent.height)), ink.width)
        lock.withLock { textCoverageCache[key] = result }
        return result
    }

    /// Cobertura de un trazado cualquiera en puntos de diseño (y hacia abajo), como las formas del documento.
    func coverage(of path: CGPath, named name: String) -> CIImage {
        if let cached = lock.withLock({ pathCoverageCache[name] }) { return cached }
        let image = rasterize(name, bounds: path.boundingBoxOfPath, strokeWidth: nil) { context in
            context.addPath(path)
            context.fillPath(using: .winding)
        }
        lock.withLock { pathCoverageCache[name] = image }
        return image
    }

    private func rasterize(_ name: String, bounds: CGRect, strokeWidth: CGFloat?, draw: (CGContext) -> Void) -> CIImage {
        let scale = space.pixelsPerPoint
        var drawBounds = bounds
        if let strokeWidth {
            drawBounds = drawBounds.insetBy(dx: -strokeWidth, dy: -strokeWidth)
        }
        let minX = floor(drawBounds.minX * scale) - 2
        let maxX = ceil(drawBounds.maxX * scale) + 2
        let minYDown = floor(drawBounds.minY * scale) - 2
        let maxYDown = ceil(drawBounds.maxY * scale) + 2
        let width = Int(maxX - minX)
        let height = Int(maxYDown - minYDown)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            preconditionFailure("No se pudo crear el contexto de rasterizado para \(name)")
        }
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        // Puntos de diseño (y hacia abajo) → píxeles del bitmap (y hacia arriba desde su borde inferior)
        context.translateBy(x: -minX, y: maxYDown)
        context.scaleBy(x: scale, y: -scale)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 1)
        draw(context)
        guard let bitmap = context.makeImage() else {
            preconditionFailure("No se pudo rasterizar \(name)")
        }
        return CIImage(cgImage: bitmap, options: [.colorSpace: NSNull()])
            .transformed(by: CGAffineTransform(translationX: minX, y: space.pixelExtent.height - maxYDown))
    }
}

private nonisolated extension ShapeKind {
    var strokeWidth: CGFloat? {
        if case .stroke(let width, _) = self { return width }
        return nil
    }
}

/// Imágenes de campo generadas en CPU (valores crudos, sin gestión de color).
nonisolated enum FieldImage {
    static func make(pixelRect: CGRect, space: DesignSpace, value: (CGPoint) -> SIMD4<Float>) -> CIImage {
        let rect = pixelRect.integral
        let width = Int(rect.width), height = Int(rect.height)
        let originX = Int(rect.minX), originY = Int(rect.minY)
        var pixels = [SIMD4<Float>](repeating: .zero, count: width * height)
        for row in 0..<height {
            // Fila 0 del bitmap = borde superior del rectángulo (y hacia arriba en Core Image)
            let yUp = originY + height - 1 - row
            for column in 0..<width {
                pixels[row * width + column] = value(space.designPoint(fromPixelCenterX: originX + column, pixelCenterY: yUp))
            }
        }
        let data = pixels.withUnsafeBufferPointer { Data(buffer: $0) }
        return CIImage(bitmapData: data, bytesPerRow: width * MemoryLayout<SIMD4<Float>>.stride,
                       size: CGSize(width: width, height: height), format: .RGBAf, colorSpace: nil)
            .transformed(by: CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }
}
