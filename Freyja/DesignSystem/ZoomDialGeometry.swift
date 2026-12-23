import CoreGraphics
import Foundation

/// Una lente (o el recorte del sensor) en la escala del zoom: factor respecto al gran angular de 24 mm y su focal
/// equivalente en 35 mm.
nonisolated struct LensStop: Equatable, Sendable {
    let zoom: Double
    let focalLengthMillimeters: Int
}

/// Las lentes del iPhone en uso y los límites del zoom, en factores respecto al gran angular (1 = 24 mm).
nonisolated struct LensLayout: Equatable, Sendable {
    let stops: [LensStop]
    let minimumZoom: Double
    let maximumZoom: Double

    /// Gran angular (24 mm, del iPhone 14 Pro en adelante) y su recorte del sensor a 2×.
    static let wide = LensStop(zoom: 1, focalLengthMillimeters: 24)
    static let sensorCrop = LensStop(zoom: 2, focalLengthMillimeters: 48)
    static let ultraWide = LensStop(zoom: 0.5, focalLengthMillimeters: 13)

    /// Teleobjetivo según su factor: 3× = 77 mm, 4× = 100 mm, 5× = 120 mm; cualquier otro, proporcional.
    static func telephoto(zoom: Double) -> LensStop {
        let known: [Double: Int] = [3: 77, 4: 100, 5: 120]
        let rounded = (zoom * 10).rounded() / 10
        return LensStop(zoom: rounded, focalLengthMillimeters: known[rounded] ?? Int((24 * rounded).rounded()))
    }

    /// Las lentes que tiene el teléfono. El 2× es el recorte del sensor del gran angular: existe siempre.
    static func make(hasUltraWide: Bool, telephotoZoom: Double?, maximumZoom: Double) -> LensLayout {
        var stops = [wide, sensorCrop]
        if hasUltraWide { stops.insert(ultraWide, at: 0) }
        if let telephotoZoom, telephotoZoom > sensorCrop.zoom + 0.05 { stops.append(telephoto(zoom: telephotoZoom)) }
        return LensLayout(stops: stops, minimumZoom: hasUltraWide ? ultraWide.zoom : 1,
                          maximumZoom: max(maximumZoom, stops.last?.zoom ?? 1))
    }

    /// Sin cámara (simulador, pruebas): un iPhone con ultra gran angular y teleobjetivo 5×.
    static let fallback = make(hasUltraWide: true, telephotoZoom: 5, maximumZoom: Double(CameraMotionTokens.maximumZoomFactor))

    /// Focal equivalente de cualquier zoom: la de la lente que queda por debajo, ampliada.
    func focalLength(atZoom zoom: Double) -> Int {
        let base = stops.last { $0.zoom <= zoom + 0.0001 } ?? stops.first ?? LensLayout.wide
        return Int((Double(base.focalLengthMillimeters) * zoom / base.zoom).rounded())
    }
}

/// Disposición de la escala del zoom sobre la cúpula: la marca amarilla está fija arriba en el centro y la escala gira debajo.
/// Los zooms menores quedan a la izquierda; cada duplicación del zoom ocupa `degreesPerDoubling` grados.
nonisolated enum ZoomDialScale {
    enum MarkKind: Sendable {
        /// Marca corta, a pasos regulares de zoom.
        case minor
        /// Marca larga, en cada lente.
        case lens
    }

    struct Mark: Sendable, Equatable {
        let kind: MarkKind
        let zoom: Double
    }

    /// Ángulo de un zoom con la escala girada al zoom actual; positivo hacia la izquierda, como `LensDialGeometry`.
    static func angle(ofZoom zoom: Double, currentZoom: Double) -> Double {
        (log2(currentZoom) - log2(zoom)) * CameraMotionTokens.zoomDialDegreesPerDoubling
    }

    /// Zoom tras girar la escala `degrees` hacia la derecha (arrastrar a la derecha trae los zooms menores al centro).
    static func zoom(from start: Double, turnedRightBy degrees: Double) -> Double {
        start * pow(2, -degrees / CameraMotionTokens.zoomDialDegreesPerDoubling)
    }

    /// Marcas de la escala: una larga en cada lente y cortas a pasos de 0,1 hasta 2×, de 0,25 hasta 5× y de 0,5 después,
    /// que quedan a una separación parecida en la escala logarítmica.
    static func marks(for layout: LensLayout) -> [Mark] {
        var marks: [Mark] = []
        var zoom = layout.minimumZoom
        while zoom <= layout.maximumZoom + 0.0001 {
            let rounded = (zoom * 100).rounded() / 100
            let isLens = layout.stops.contains { abs($0.zoom - rounded) < 0.001 }
            marks.append(Mark(kind: isLens ? .lens : .minor, zoom: rounded))
            zoom = rounded + (rounded < 2 - 0.0001 ? 0.1 : (rounded < 5 - 0.0001 ? 0.25 : 0.5))
        }
        // Una lente que no cae en un paso (un teleobjetivo de 3,5×, por ejemplo) tiene igualmente su marca larga
        for stop in layout.stops where !marks.contains(where: { abs($0.zoom - stop.zoom) < 0.001 }) {
            marks.append(Mark(kind: .lens, zoom: stop.zoom))
        }
        return marks.sorted { $0.zoom < $1.zoom }
    }

    /// Cómo se escribe un factor: «0,5», «1», «2,3», con la coma o el punto del idioma.
    static func factorText(_ zoom: Double, showsTimes: Bool) -> String {
        let number = zoom.formatted(.number.precision(.fractionLength(0...1)))
        return showsTimes ? "\(number)×" : number
    }

    static func focalText(_ millimeters: Int) -> String {
        "\(millimeters) mm"
    }

    /// La focal como la escribe la escala del diseño v2: «52MM», pegada y en mayúsculas.
    static func dialFocalText(_ millimeters: Int) -> String {
        "\(millimeters)MM"
    }
}

/// Geometría de la rueda del zoom, en puntos de diseño, tomada del diseño v2 (MainZoom), que sustituye a la cúpula del v1:
/// un círculo del que cuelgan las marcas, con los textos a lo largo del radio. Con giro 0 reproduce el documento.
nonisolated enum ZoomDialMetrics {
    private typealias Zoom = DesignV2StyleSheet.Zoom

    /// El círculo de la rueda; solo se ve la parte que queda por encima de la barra inferior.
    static var wheelFrame: CGRect { Zoom.wheel.frame }
    static var wheelCenter: CGPoint { CGPoint(x: Zoom.wheel.frame.midX, y: Zoom.wheel.frame.midY) }
    /// Opacidad del negro que oscurece la rueda.
    static var wheelTintOpacity: CGFloat { CGFloat(Zoom.wheel.opacity) }
    /// Largo de las marcas de las lentes y de la marca fija del centro.
    static var tickLength: CGFloat { Zoom.centerTick.frame.height }
    /// Distancia del centro de la rueda al extremo exterior de las marcas.
    static var tickOuterRadius: CGFloat { wheelCenter.y - Zoom.centerTick.frame.minY }
    /// Distancia del centro de la rueda al principio (lado exterior) de los factores.
    static var factorOuterRadius: CGFloat { wheelCenter.y - Zoom.currentFactorLabel.frame.minY }
    /// Altura de mayúscula del factor (las lentes y la lectura actual): el texto va girado, así que es el ancho de su caja.
    static var factorCapHeight: CGFloat { Zoom.currentFactorLabel.frame.width }
    /// Altura de mayúscula de la focal de la lectura actual.
    static var focalCapHeight: CGFloat { Zoom.currentFocalLabel.frame.width }
    /// Hueco entre el final del factor y el principio de la focal, a lo largo del radio.
    static var focalGap: CGFloat { Zoom.currentFocalLabel.frame.minY - Zoom.currentFactorLabel.frame.maxY }

    /// Punto a `radius` del centro de la rueda en el ángulo dado (grados, positivo hacia la izquierda; 0 arriba).
    static func point(atDegrees angle: Double, radius: CGFloat) -> CGPoint {
        let radians = angle * .pi / 180
        return CGPoint(x: wheelCenter.x - radius * CGFloat(sin(radians)), y: wheelCenter.y - radius * CGFloat(cos(radians)))
    }

    /// Ángulo al que el extremo exterior de las marcas llega a `edgeY` (el borde superior de la barra inferior): ahí la
    /// escala ha terminado de desvanecerse.
    static func fadeEndDegrees(visibleUpTo edgeY: CGFloat) -> Double {
        let cosine = min(max(Double((wheelCenter.y - edgeY) / tickOuterRadius), -1), 1)
        return acos(cosine) * 180 / .pi
    }

    /// Radio sobre el que un arrastre horizontal se convierte en giro, para que la escala siga al dedo: el de las marcas.
    static var dragRadius: Double { Double(tickOuterRadius) }
}
