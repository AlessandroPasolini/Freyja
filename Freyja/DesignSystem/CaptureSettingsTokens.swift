// Tipos del popover «Ajustes de captura». Los valores viven en Generated/CaptureSettingsStyleSheet.swift (desde Ajustes.pxd)
// y la colocación en la pantalla, en CameraMotionTokens.swift. Longitudes en puntos del documento, relativas al globo.
import CoreGraphics
import Foundation

nonisolated enum PopoverTextAlignment: Sendable {
    case leading, trailing
}

/// Texto del popover: caja (ya sin los márgenes internos de Pixelmator), fuente del sistema, gris y opacidad.
/// El texto en sí está en Swift, para poder traducirlo.
nonisolated struct PopoverTextToken: Sendable {
    let frame: CGRect
    let size: CGFloat
    let weight: GlyphWeight
    /// Espaciado entre letras, en puntos del documento.
    let tracking: CGFloat
    let gray: Double
    let opacity: Double
    let alignment: PopoverTextAlignment
}

nonisolated struct CaptureSettingsBalloonToken: Sendable {
    let size: CGSize
    let cornerRadius: CGFloat
    /// Degradado radial desde el centro del globo hasta medio ancho; más allá (la cola) se queda en `edgeGray`.
    let centerGray: Double
    let edgeGray: Double
    let tailGray: Double
    /// Opacidad del relleno: el fondo se ve a través del globo.
    let fillOpacity: Double
    /// Cola bajo el borde inferior del globo, con la punta en `tailTip`.
    let tailPathData: String
    let tailTip: CGPoint
    let tailBaseWidth: CGFloat
    /// Halo oscuro alrededor del globo: opacidad del negro y desenfoque (sigma) en puntos del documento.
    let haloOpacity: Double
    let haloSigma: CGFloat
}

nonisolated struct CaptureSettingsRowToken: Sendable {
    let label: PopoverTextToken
    let value: PopoverTextToken
    /// Caja de la flecha del menú; la app dibuja el SF Symbol `chevron.down` ajustado a ella.
    let chevron: CGRect
    let chevronGray: Double
}

nonisolated struct CaptureSettingsSliderToken: Sendable {
    let title: PopoverTextToken
    let value: PopoverTextToken
    let track: CGRect
    let trackCornerRadius: CGFloat
    let trackGray: Double
    /// Tramo del carril a la izquierda del mando.
    let fillGray: Double
    let thumbSize: CGSize
    let thumbCornerRadius: CGFloat
    let thumbGray: Double
    /// Posición de cada marca como fracción del carril. Coinciden con el recorrido del centro del mando:
    /// la primera y la última están a medio mando de los extremos.
    let tickFractions: [Double]
    let tickCenterY: CGFloat
    let tickDiameter: CGFloat
    let tickGray: Double
    let tickOpacity: Double
    /// Opacidad de toda la sección cuando el formato no admite compresión.
    let disabledOpacity: Double

    /// Centro del mando, en x del documento, para un valor en [0, 1]: recorre el carril sin salirse de él.
    func thumbCenterX(for value: Double) -> CGFloat {
        let travel = track.width - thumbSize.width
        return track.minX + thumbSize.width / 2 + travel * CGFloat(min(max(value, 0), 1))
    }

    /// Valor en [0, 1] para un punto x del documento; inverso de `thumbCenterX(for:)`.
    func value(atDocumentX x: CGFloat) -> Double {
        let travel = track.width - thumbSize.width
        guard travel > 0 else { return 0 }
        return Double(min(max((x - track.minX - thumbSize.width / 2) / travel, 0), 1))
    }

    /// Marcas que el valor ha alcanzado (0 en el extremo izquierdo). Cambia justo al pasar por encima de una.
    func ticksReached(by value: Double) -> Int {
        let steps = Double(max(tickFractions.count - 1, 1))
        return Int((min(max(value, 0), 1) * steps + 1e-9).rounded(.down))
    }
}

/// Colocación del popover en el lienzo (puntos de diseño): casi todo el ancho, con la punta de la cola sobre el botón
/// que lo abre. Si la cola a tamaño completo invadiera la esquina redondeada, se encoge lo justo.
nonisolated struct CaptureSettingsLayout: Sendable {
    /// Puntos de diseño por punto del documento.
    let documentScale: CGFloat
    /// Esquina superior izquierda del globo en el lienzo.
    let balloonOrigin: CGPoint
    /// Escala adicional de la cola (≤ 1).
    let tailScale: CGFloat
    /// Punta de la cola en el lienzo.
    let tailTip: CGPoint

    init(anchor: CGRect, canvasWidth: CGFloat, margin: CGFloat, anchorGap: CGFloat,
         balloon: CaptureSettingsBalloonToken = CaptureSettingsStyleSheet.balloon) {
        let scale = (canvasWidth - 2 * margin) / balloon.size.width
        let tip = CGPoint(x: anchor.midX, y: anchor.minY - anchorGap)
        let corner = balloon.cornerRadius * scale
        let halfBase = balloon.tailBaseWidth / 2 * scale
        // Hueco entre la punta y la esquina redondeada más cercana
        let room = min(tip.x - (margin + corner), canvasWidth - margin - corner - tip.x)
        let tail = min(max(room / halfBase, 0), 1)
        let tailHeight = (balloon.tailTip.y - balloon.size.height) * scale * tail
        documentScale = scale
        tailScale = tail
        tailTip = tip
        balloonOrigin = CGPoint(x: margin, y: tip.y - tailHeight - balloon.size.height * scale)
    }

    /// Globo y cola en el lienzo.
    var frame: CGRect {
        let balloon = CaptureSettingsStyleSheet.balloon
        return CGRect(x: balloonOrigin.x, y: balloonOrigin.y,
                      width: balloon.size.width * documentScale, height: tailTip.y - balloonOrigin.y)
    }

    /// Punto del documento (relativo al globo) en el lienzo.
    func canvasPoint(fromDocument point: CGPoint) -> CGPoint {
        CGPoint(x: balloonOrigin.x + point.x * documentScale, y: balloonOrigin.y + point.y * documentScale)
    }

    func canvasRect(fromDocument rect: CGRect) -> CGRect {
        let origin = canvasPoint(fromDocument: rect.origin)
        return CGRect(x: origin.x, y: origin.y, width: rect.width * documentScale, height: rect.height * documentScale)
    }

    /// Contorno del globo con su cola, en puntos de diseño relativos a `frame.origin`.
    var balloonPath: CGPath {
        let balloon = CaptureSettingsStyleSheet.balloon
        let path = CGMutablePath()
        path.addRoundedRect(in: CGRect(origin: .zero, size: CGSize(width: balloon.size.width * documentScale,
                                                                    height: balloon.size.height * documentScale)),
                            cornerWidth: balloon.cornerRadius * documentScale, cornerHeight: balloon.cornerRadius * documentScale)
        // La cola del documento se encoge alrededor de su punta y se lleva a la punta real
        let tipInFrame = CGPoint(x: tailTip.x - balloonOrigin.x, y: tailTip.y - balloonOrigin.y)
        let tailScaleTotal = documentScale * tailScale
        let transform = CGAffineTransform(translationX: -balloon.tailTip.x, y: -balloon.tailTip.y)
            .concatenating(CGAffineTransform(scaleX: tailScaleTotal, y: tailScaleTotal))
            .concatenating(CGAffineTransform(translationX: tipInFrame.x, y: tipInFrame.y))
        path.addPath(PathDataParser.path(from: balloon.tailPathData), transform: transform)
        return path
    }
}
