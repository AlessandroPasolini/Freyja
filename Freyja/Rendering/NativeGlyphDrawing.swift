import CoreGraphics
import CoreText
import UIKit

/// Dibuja glifos del sistema (SF Symbols o texto con la fuente del sistema) ajustados a la caja del trazado del documento.
/// El contexto debe estar en puntos de diseño con y hacia abajo, como el de `ShapeRasterizer`.
/// Se usa desde el hilo de render y desde la cola de horneado: el dibujo de UIKit y CoreText en un contexto propio es
/// seguro fuera del hilo principal.
nonisolated enum NativeGlyphDrawing {
    static func draw(_ glyph: NativeGlyph, in bounds: CGRect, context: CGContext) {
        switch glyph {
        case .symbol(let name, let weight, let quarterTurns):
            drawSymbol(named: name, weight: weight, quarterTurnsClockwise: quarterTurns, in: bounds, context: context)
        case .text(let string, let weight, let width):
            drawText(string, weight: weight, width: width, in: bounds, context: context)
        }
    }

    // MARK: - SF Symbols

    private struct SymbolArtwork {
        let image: UIImage
        /// Caja de la tinta dentro de `image.size`: el lienzo del símbolo incluye márgenes que el trazado del documento no tiene.
        let inkRect: CGRect
    }

    // unsafe: solo se toca con `artworkLock`
    private nonisolated(unsafe) static var artworkCache: [String: SymbolArtwork] = [:]
    private static let artworkLock = NSLock()

    private static func drawSymbol(named name: String, weight: GlyphWeight, quarterTurnsClockwise: Int, in bounds: CGRect, context: CGContext) {
        guard let artwork = symbolArtwork(named: name, weight: weight) else {
            preconditionFailure("SF Symbol no disponible: \(name)")
        }
        let isSideways = quarterTurnsClockwise % 2 != 0
        let ink = artwork.inkRect
        // Escala en el espacio del símbolo: al girar un cuarto de vuelta su ancho ocupa el alto de la caja
        let scaleX = (isSideways ? bounds.height : bounds.width) / ink.width
        let scaleY = (isSideways ? bounds.width : bounds.height) / ink.height
        context.saveGState()
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: CGFloat(quarterTurnsClockwise) * .pi / 2)
        context.scaleBy(x: scaleX, y: scaleY)
        context.translateBy(x: -ink.midX, y: -ink.midY)
        UIGraphicsPushContext(context)
        artwork.image.draw(in: CGRect(origin: .zero, size: artwork.image.size))
        UIGraphicsPopContext()
        context.restoreGState()
    }

    /// Dibuja un símbolo de la app en la posición de un símbolo del documento: al mismo cuerpo que este (la escala que lo
    /// ajusta a su caja), con sus propias proporciones y con la tinta centrada en la caja. Así las variantes de un icono,
    /// más anchas o más estrechas, conservan el tamaño óptico del documento en lugar de estirarse a su caja.
    static func drawSymbol(named name: String, weight: GlyphWeight, quarterTurnsClockwise: Int,
                           sizedLike documentGlyph: NativeGlyph, in bounds: CGRect, context: CGContext) {
        guard case .symbol(let documentName, let documentWeight, let documentTurns) = documentGlyph,
              let reference = symbolArtwork(named: documentName, weight: documentWeight),
              let artwork = symbolArtwork(named: name, weight: weight) else {
            preconditionFailure("SF Symbol no disponible: \(name)")
        }
        let referenceSideways = documentTurns % 2 != 0
        // Escala media del símbolo del documento: ambos ejes coinciden salvo por el redondeo del trazado
        let scale = ((referenceSideways ? bounds.height : bounds.width) / reference.inkRect.width
            + (referenceSideways ? bounds.width : bounds.height) / reference.inkRect.height) / 2
        let ink = artwork.inkRect
        context.saveGState()
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: CGFloat(quarterTurnsClockwise) * .pi / 2)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -ink.midX, y: -ink.midY)
        UIGraphicsPushContext(context)
        artwork.image.draw(in: CGRect(origin: .zero, size: artwork.image.size))
        UIGraphicsPopContext()
        context.restoreGState()
    }

    private static func symbolArtwork(named name: String, weight: GlyphWeight) -> SymbolArtwork? {
        let key = "\(name)|\(weight.rawValue)"
        if let cached = artworkLock.withLock({ artworkCache[key] }) { return cached }
        // Escala mediana explícita: es la de todos los iconos, también la de los del documento
        let configuration = UIImage.SymbolConfiguration(pointSize: 100, weight: symbolWeight(weight), scale: .medium)
            .applying(UIImage.SymbolConfiguration.preferringMonochrome())
        guard let symbol = UIImage(systemName: name, withConfiguration: configuration) else { return nil }
        let image = symbol.withTintColor(.white, renderingMode: .alwaysOriginal)
        let artwork = SymbolArtwork(image: image, inkRect: inkRect(of: image))
        artworkLock.withLock { artworkCache[key] = artwork }
        return artwork
    }

    /// Caja de la tinta: píxeles con alfa ≥ 0,5 a 8×, con el borde afinado a subpíxel por el alfa del primer y último píxel.
    /// A los tamaños de la interfaz un punto del símbolo mide unos 0,75 px, así que un error de 1/4 de punto ya se ve
    /// como un borde desplazado.
    private static func inkRect(of image: UIImage) -> CGRect {
        let oversampling: CGFloat = 8
        let width = Int(ceil(image.size.width * oversampling)), height = Int(ceil(image.size.height * oversampling))
        // Escala exacta por eje: con un tamaño fraccionario, redondear el lienzo desplazaría la tinta
        let scaleX = CGFloat(width) / image.size.width, scaleY = CGFloat(height) / image.size.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue),
              let data = context.data else { return CGRect(origin: .zero, size: image.size) }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scaleX, y: -scaleY)
        UIGraphicsPushContext(context)
        image.draw(in: CGRect(origin: .zero, size: image.size))
        UIGraphicsPopContext()
        // La fila 0 de la memoria es la de arriba: coincide con y hacia abajo del símbolo
        let alpha = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: width * height)
        guard let ink = InkEdges(alpha: alpha, width: width, height: height) else { return CGRect(origin: .zero, size: image.size) }
        return CGRect(x: ink.minX / scaleX, y: ink.minY / scaleY, width: (ink.maxX - ink.minX) / scaleX, height: (ink.maxY - ink.minY) / scaleY)
    }

    private static func symbolWeight(_ weight: GlyphWeight) -> UIImage.SymbolWeight {
        switch weight {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        }
    }

    // MARK: - Texto

    private static func drawText(_ string: String, weight: GlyphWeight, width: GlyphWidth, in bounds: CGRect, context: CGContext) {
        // El alto de la caja es el de las mayúsculas: de ahí sale el cuerpo, en puntos de diseño, para que el tamaño óptico
        // automático elija la variante Display igual que en el documento
        let probe = systemFont(size: 100, weight: weight, width: width)
        let fontSize = bounds.height / (probe.capHeight / probe.pointSize)
        let font = systemFont(size: fontSize, weight: weight, width: width)
        let natural = outline(of: string, font: font, kerning: 0)
        let gaps = CGFloat(max(string.count - 1, 1))
        let kerning = (bounds.width - natural.boundingBoxOfPath.width) / gaps
        let path = outline(of: string, font: font, kerning: kerning)
        let ink = path.boundingBoxOfPath
        context.saveGState()
        // Del espacio de CoreText (y hacia arriba, línea base en 0) a la caja del documento (y hacia abajo)
        context.translateBy(x: bounds.minX - ink.minX, y: bounds.maxY + ink.minY)
        context.scaleBy(x: 1, y: -1)
        context.addPath(path)
        context.setFillColor(UIColor.white.cgColor)
        context.fillPath(using: .winding)
        context.restoreGState()
    }

    /// Contorno de un texto con la fuente del sistema cuya mayúscula mide `capHeight`, en el espacio de CoreText
    /// (y hacia arriba, línea base en 0).
    /// `tracking`: espacio extra entre letras, en fracción del cuerpo.
    static func textOutline(_ string: String, capHeight: CGFloat, weight: GlyphWeight = .regular, tracking: CGFloat = 0) -> CGPath {
        let probe = systemFont(size: 100, weight: weight, width: .standard)
        let size = capHeight / (probe.capHeight / probe.pointSize)
        let font = systemFont(size: size, weight: weight, width: .standard)
        return outline(of: string, font: font, kerning: tracking * size)
    }

    /// El primer SF Symbol de la lista que existe en el sistema.
    static func firstAvailableSymbol(_ names: [String]) -> String? {
        names.first { UIImage(systemName: $0) != nil }
    }

    private static func outline(of string: String, font: UIFont, kerning: CGFloat) -> CGPath {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .kern: kerning]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        let path = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            let runAttributes = CTRunGetAttributes(run) as NSDictionary
            let runFont = runAttributes[kCTFontAttributeName] as! CTFont
            for (glyph, position) in zip(glyphs, positions) {
                if let glyphPath = CTFontCreatePathForGlyph(runFont, glyph, nil) {
                    path.addPath(glyphPath, transform: CGAffineTransform(translationX: position.x, y: position.y))
                }
            }
        }
        return path
    }

    private static func systemFont(size: CGFloat, weight: GlyphWeight, width: GlyphWidth) -> UIFont {
        let fontWeight: UIFont.Weight = switch weight {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        }
        let fontWidth: UIFont.Width = switch width {
        case .compressed: .compressed
        case .condensed: .condensed
        case .standard: .standard
        case .expanded: .expanded
        }
        return UIFont.systemFont(ofSize: size, weight: fontWeight, width: fontWidth)
    }
}

/// Bordes de la tinta de un mapa de alfa (fila 0 arriba), en píxeles: donde el máximo por columna y por fila cruza 0,5
/// por primera y última vez, afinado con el máximo de la columna o fila exterior. Se buscan las primeras filas y columnas
/// con tinta desde cada lado y se para en cuanto aparecen: el resultado es el mismo que con los perfiles completos.
nonisolated struct InkEdges: Equatable {
    let minX: CGFloat
    let maxX: CGFloat
    let minY: CGFloat
    let maxY: CGFloat

    init(minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat) {
        self.minX = minX
        self.maxX = maxX
        self.minY = minY
        self.maxY = maxY
    }

    /// Alfa ≥ 0,5 en 8 bits: `valor / 255 >= 0,5`.
    private static let inkThreshold: UInt8 = 128

    init?(alpha: UnsafeBufferPointer<UInt8>, width: Int, height: Int) {
        guard width > 0, height > 0, alpha.count >= width * height else { return nil }
        let threshold = Self.inkThreshold
        func rowHasInk(_ row: Int) -> Bool {
            let start = row * width
            for index in start..<(start + width) where alpha[index] >= threshold { return true }
            return false
        }
        func rowPeak(_ row: Int) -> UInt8 {
            let start = row * width
            var peak: UInt8 = 0
            for index in start..<(start + width) where alpha[index] > peak { peak = alpha[index] }
            return peak
        }
        guard let firstRow = (0..<height).first(where: rowHasInk), let lastRow = (0..<height).reversed().first(where: rowHasInk) else {
            return nil
        }
        // Fuera de [firstRow, lastRow] no hay alfa ≥ 0,5: las columnas con tinta se buscan solo en esas filas
        func columnHasInk(_ column: Int) -> Bool {
            for row in firstRow...lastRow where alpha[row * width + column] >= threshold { return true }
            return false
        }
        func columnPeak(_ column: Int) -> UInt8 {
            var peak: UInt8 = 0
            for row in 0..<height where alpha[row * width + column] > peak { peak = alpha[row * width + column] }
            return peak
        }
        guard let firstColumn = (0..<width).first(where: columnHasInk),
              let lastColumn = (0..<width).reversed().first(where: columnHasInk) else { return nil }
        // Con cobertura lineal, un píxel de alfa a cubierto desde su borde exterior deja el borde a (1 − a) de ese lado
        func outer(_ peak: UInt8) -> CGFloat { CGFloat(peak) / 255 }
        minX = CGFloat(firstColumn) - (firstColumn > 0 ? outer(columnPeak(firstColumn - 1)) : 0)
        maxX = CGFloat(lastColumn + 1) + (lastColumn < width - 1 ? outer(columnPeak(lastColumn + 1)) : 0)
        minY = CGFloat(firstRow) - (firstRow > 0 ? outer(rowPeak(firstRow - 1)) : 0)
        maxY = CGFloat(lastRow + 1) + (lastRow < height - 1 ? outer(rowPeak(lastRow + 1)) : 0)
    }
}
