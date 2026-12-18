// Tipos de la hoja de estilos. Los valores viven en Generated/ (desde el .pxd) y en CameraMotionTokens.swift (interacción).
// Lógica unificada: cada elemento = forma × color × cadena de efectos × modo de fusión × opacidad,
// compuesto de abajo arriba sobre sRGB codificado (gamma), como Pixelmator Pro.
import CoreGraphics
import Foundation

nonisolated struct RGBA: Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double
}

nonisolated enum BlendMode: Int, Sendable {
    // Los valores enteros son los que recibe el kernel `blendLayer`
    case normal = 0
    case screen = 1
    case overlay = 2
    case luminosity = 3
}

nonisolated enum ShapeKind: Hashable, Sendable {
    case fill
    case stroke(width: CGFloat, lineCap: CGLineCap)
}

nonisolated struct ShapeToken: Sendable {
    let tag: ShapeTag
    let pixelmatorLayerID: Int
    let pixelmatorName: String
    let role: String
    let kind: ShapeKind
    /// Caja envolvente en puntos de diseño (y hacia abajo).
    let bounds: CGRect
    /// Subconjunto de SVG (M, L, C, Z) con coordenadas absolutas en puntos de diseño.
    let pathData: String
    /// Si existe, el render dibuja este glifo nativo ajustado a `bounds` en lugar del trazado.
    var nativeGlyph: NativeGlyph? = nil

    var path: CGPath { PathDataParser.path(from: pathData) }
}

nonisolated enum GlyphWeight: String, Sendable {
    case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black
}

nonisolated enum GlyphWidth: String, Sendable {
    case compressed, condensed, standard, expanded
}

/// Glifo que la app dibuja con el sistema (SF Symbols o la fuente del sistema) en lugar del trazado aplanado del .pxd.
/// Se ajusta a la caja del trazado, así que conserva las proporciones y la posición del documento.
nonisolated enum NativeGlyph: Hashable, Sendable {
    /// `quarterTurnsClockwise` gira el símbolo antes de ajustarlo: la interfaz del documento está pensada en apaisado.
    case symbol(name: String, weight: GlyphWeight, quarterTurnsClockwise: Int)
    /// El espaciado se reparte para que el texto ocupe la caja del documento.
    case text(String, weight: GlyphWeight, width: GlyphWidth)
}

nonisolated struct TiltShiftToken: Sendable {
    enum Kind: Hashable, Sendable { case linear, radial }

    let kind: Kind
    /// Centro absoluto en puntos de diseño (y hacia abajo).
    let center: CGPoint
    /// Radio de foco (radial) o semiancho de la franja enfocada (lineal), en puntos.
    let focusSize: CGFloat
    /// Ángulo de la franja en radianes, convención de Pixelmator (y hacia arriba, antihorario).
    let angle: CGFloat
    /// Fracción de `focusSize` que ocupa la rampa de enfocado a desenfocado.
    let transition: CGFloat
    /// Sigma gaussiana (puntos) donde el desenfoque es máximo.
    let maxSigma: CGFloat

    /// 0 = enfocado, 1 = desenfoque máximo. Rampa smoothstep desde focusSize·(1−transition) hasta focusSize.
    func blurAmount(atDesignPoint point: CGPoint) -> Double {
        let distance: Double
        switch kind {
        case .radial:
            distance = hypot(Double(point.x - center.x), Double(point.y - center.y))
        case .linear:
            // Normal de la línea en coordenadas y-down: (−sin a, −cos a)
            distance = abs(Double(point.x - center.x) * -sin(Double(angle)) + Double(point.y - center.y) * -cos(Double(angle)))
        }
        let rampStart = Double(focusSize) * (1 - Double(transition))
        let rampLength = max(Double(focusSize) * Double(transition), 1e-9)
        return Smoothstep.unit((distance - rampStart) / rampLength)
    }
}

nonisolated enum EffectToken: Sendable {
    /// Forma "max" de CIBloom: s + intensidad·(max(s, gauss(s, sigma)) − s).
    case bloom(sigma: CGFloat, intensity: CGFloat)
    case tiltShift(TiltShiftToken)
    /// Exposición sobre valores sRGB codificados: rgb·2^ev, sin linealizar, como en el documento.
    case exposure(ev: CGFloat)
    case gaussianBlur(sigma: CGFloat)
    /// Convolución con un disco antialias de radio `radius` con anillo exterior de grosor radius·ringSize y peso ringAmount.
    case bokehDisc(radius: CGFloat, ringAmount: CGFloat, ringSize: CGFloat)
}

nonisolated struct ShadowToken: Sendable {
    let color: RGBA
    let opacity: CGFloat
    /// Sigma gaussiana en puntos; distancia 0, así que es un halo centrado.
    let sigma: CGFloat
}

nonisolated struct StyledLayerToken: Sendable {
    let shape: ShapeTag
    let color: RGBA
    let blend: BlendMode
    let opacity: CGFloat
    let effects: [EffectToken]
    let shadows: [ShadowToken]
}

nonisolated struct ClipShape: Sendable {
    let shape: ShapeTag
    let alpha: CGFloat
}

nonisolated struct FrostedPanelsRecipe: Sendable {
    let sourceSigma: CGFloat
    let sourceExposureEV: CGFloat
    /// Formas negras opacas bajo el cristal (grupo "2" del documento).
    let opaqueBlackShapes: [ShapeTag]
    /// Formas cuyo alfa recorta la copia desenfocada (grupo "1" del documento).
    let clipShapes: [ClipShape]
}

nonisolated struct SpotlightToken: Sendable {
    /// Posición de la luz: x, y en puntos y-down; z = altura sobre el plano, en puntos.
    let light: SIMD3<Double>
    let target: SIMD3<Double>
    let concentration: Double
    let gain: Double

    func offsetBy(designY: Double) -> SpotlightToken {
        SpotlightToken(light: light + SIMD3(0, designY, 0), target: target + SIMD3(0, designY, 0), concentration: concentration, gain: gain)
    }

    /// Ganancia de un foco tipo CISpotLight sobre una superficie de normal (0, 0, 1).
    func gain(atDesignPoint point: CGPoint) -> Double {
        var toLight = SIMD3<Double>(light.x - Double(point.x), light.y - Double(point.y), light.z)
        toLight /= (toLight * toLight).sum().squareRoot()
        var spotDirection = target - light
        spotDirection /= (spotDirection * spotDirection).sum().squareRoot()
        let cosine = max(0, -(toLight * spotDirection).sum())
        return gain * pow(cosine, concentration) * toLight.z
    }
}

nonisolated struct LensDialLightRecipe: Sendable {
    let mask: ShapeTag
    let sigma: CGFloat
    let exposureEV: CGFloat
    let spotlight: SpotlightToken
}

nonisolated struct ScrimRecipe: Sendable {
    enum Edge: Sendable { case top, bottom }

    let mask: ShapeTag
    let color: RGBA
    let opacity: CGFloat
    /// Borde donde el velo alcanza su opacidad máxima.
    let opaqueEdge: Edge
    /// Mezcla entre interpolación lineal (0) y smoothstep (1), medida en el render original.
    let smoothness: CGFloat

    func alpha(atDesignY y: CGFloat, bounds: CGRect) -> Double {
        var t = Double((y - bounds.minY) / bounds.height)
        if opaqueEdge == .top { t = 1 - t }
        t = min(max(t, 0), 1)
        return Double(opacity) * (t + Double(smoothness) * (Smoothstep.unit(t) - t))
    }
}

nonisolated struct ClippedEffectsToken: Sendable {
    let clipShape: ShapeTag
    let effects: [EffectToken]
}

/// Equivalente medido del preset propietario "LightLeakRigel": tinte multiplicativo radial más un punto caliente angular.
nonisolated struct LightLeakToken: Sendable {
    let mask: ShapeTag
    let center: CGPoint
    let radiusStart: Double
    let radiusStep: Double
    let base: [SIMD3<Double>]
    let hotspot: [SIMD3<Double>]
    /// Ángulo del punto caliente (radianes, y hacia arriba).
    let hotspotAngle: Double
    let hotspotKappa: Double

    func tint(atDesignPoint point: CGPoint) -> SIMD3<Double> {
        let dx = Double(point.x - center.x), dy = Double(point.y - center.y)
        let index = Int(floor((hypot(dx, dy) - radiusStart) / radiusStep))
        guard index >= 0, index < base.count else { return SIMD3(repeating: 1) }
        let hotspotWeight = exp(hotspotKappa * (cos(atan2(-dy, dx) - hotspotAngle) - 1))
        return base[index] + hotspot[index] * hotspotWeight
    }
}

nonisolated struct ShutterRecipe: Sendable {
    let layers: [StyledLayerToken]
    let clippedEffects: ClippedEffectsToken
    let luminosityVeil: StyledLayerToken
    let lightLeak: LightLeakToken
}

/// Equivalente medido de la pila del panel de la hoja de ajustes: gris = desplazamiento + ganancia · luminancia del fondo.
/// Ambos campos son bilineales sobre una rejilla de `columns` × `rows` puntos que cubre la caja del panel.
nonisolated struct SettingsPanelRecipe: Sendable {
    let shape: ShapeTag
    let columns: Int
    let rows: Int
    /// Por filas, de arriba abajo.
    let offset: [Double]
    let gain: [Double]

    func offset(atDesignPoint point: CGPoint) -> Double { field(offset, at: point) }
    func gain(atDesignPoint point: CGPoint) -> Double { field(gain, at: point) }

    private func field(_ values: [Double], at point: CGPoint) -> Double {
        let bounds = CameraShapes[shape].bounds
        let u = min(max(Double((point.x - bounds.minX) / bounds.width), 0), 1) * Double(columns - 1)
        let v = min(max(Double((point.y - bounds.minY) / bounds.height), 0), 1) * Double(rows - 1)
        let column = min(Int(u.rounded(.down)), columns - 2), row = min(Int(v.rounded(.down)), rows - 2)
        let fu = u - Double(column), fv = v - Double(row)
        func value(_ c: Int, _ r: Int) -> Double { values[r * columns + c] }
        return value(column, row) * (1 - fu) * (1 - fv) + value(column + 1, row) * fu * (1 - fv)
            + value(column, row + 1) * (1 - fu) * fv + value(column + 1, row + 1) * fu * fv
    }
}

/// Una opción de la cuadrícula: círculo negro en overlay, glifo y texto, cada uno con su halo.
nonisolated struct SettingsOptionRecipe: Sendable {
    let circle: StyledLayerToken
    let glyph: StyledLayerToken
    let label: StyledLayerToken
}

nonisolated enum GlassControlName: String, Sendable {
    case zoomPill, buttonLeft, buttonRight, buttonSwitch, gallery
}

nonisolated struct GlassControlRecipe: Sendable {
    let name: GlassControlName
    /// De abajo arriba: base en overlay y brillo en screen, con la misma cadena de efectos.
    let layers: [StyledLayerToken]
}

nonisolated struct GalleryThumbnailToken: Sendable {
    let mask: ShapeTag
    /// Densidad de máscara de Pixelmator: fuera de la forma queda 1 − densidad de opacidad.
    let maskDensity: Double
    /// Hueco de la miniatura: la foto de la fototeca lo cubre sin deformarse y se recorta al centro.
    let frame: CGRect
}

/// Pista del selector de lente: marcas y textos radiales a `pivot` que siguen el contorno de la cúpula.
nonisolated struct LensDialTrackToken: Sendable {
    struct ElementKind: Sendable {
        /// Ángulos de reposo del diseño en grados; positivo hacia la izquierda.
        let restAngleLeft: Double
        let restAngleCenter: Double
        let restAngleRight: Double
        /// Centro del elemento central en reposo; es el que se reutiliza girado para todos los demás.
        let restCenter: CGPoint
        /// Margen hasta el contorno de la cúpula: baseInset + growth·sin²(φ), con growth según el lado.
        let baseInset: Double
        let insetGrowthLeft: Double
        let insetGrowthRight: Double
    }

    let pivot: CGPoint
    let edgeAngleStart: Double
    let edgeAngleStep: Double
    /// Distancia del pivote al contorno de la cúpula, muestreada cada `edgeAngleStep` grados.
    let edgeRadius: [Double]
    let detentDegrees: Double
    /// Elementos a cada lado del central (índices −elementRange…elementRange).
    let elementRange: Int
    let tick: ElementKind
    let label: ElementKind
}

nonisolated enum Smoothstep {
    static func unit(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

nonisolated enum PathDataParser {
    static func path(from data: String) -> CGPath {
        let path = CGMutablePath()
        let tokens = data.split(separator: " ")
        var index = 0
        func number() -> CGFloat {
            defer { index += 1 }
            return CGFloat(Double(tokens[index]) ?? 0)
        }
        while index < tokens.count {
            let command = tokens[index]
            index += 1
            switch command {
            case "M": path.move(to: CGPoint(x: number(), y: number()))
            case "L": path.addLine(to: CGPoint(x: number(), y: number()))
            case "C":
                let control1 = CGPoint(x: number(), y: number())
                let control2 = CGPoint(x: number(), y: number())
                path.addCurve(to: CGPoint(x: number(), y: number()), control1: control1, control2: control2)
            case "Z": path.closeSubpath()
            default: preconditionFailure("Comando de trazado no soportado: \(command)")
            }
        }
        return path
    }
}
