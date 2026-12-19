import CoreGraphics
import Foundation

/// Opción de un botón de la barra superior con varios estados: cada pulsación pasa a la siguiente y, tras la última,
/// vuelve a la primera. La primera es la opción por omisión.
nonisolated protocol CyclingOption: CaseIterable, Equatable, Sendable where AllCases == [Self] {}

nonisolated extension CyclingOption {
    var next: Self {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else { return self }
        return all[(index + 1) % all.count]
    }

    var isDefault: Bool { self == Self.allCases.first }
}

/// Color de un icono que no está en su opción por omisión.
nonisolated enum IconTint: Sendable {
    /// Cualquier opción distinta de la de omisión.
    case highlighted
    /// Linterna encendida todo el tiempo: avisa de que la luz sigue encendida aunque no se esté disparando.
    case warning
}

// MARK: - Cuadrícula

nonisolated enum GridMode: String, CyclingOption {
    case none, thirds, fifths, golden

    var symbolName: String {
        switch self {
        case .none, .thirds: "squareshape.split.2x2.dotted.inside"
        case .fifths: "squareshape.split.3x3"
        case .golden: "dot.squareshape.split.2x2"
        }
    }

    var displayName: String {
        switch self {
        case .none: String(localized: "Sin cuadrícula")
        case .thirds: String(localized: "Cuadrícula 3 × 3")
        case .fifths: String(localized: "Cuadrícula 5 × 5")
        case .golden: String(localized: "Cuadrícula áurea")
        }
    }
}

// MARK: - Proporción

/// Relación de aspecto de la toma, en el orden en que la recorre el botón: de la menos a la más alta, para que las barras
/// cambien poco de una a la siguiente y la proporción del teléfono solo se cruce una vez al subir. Empieza por la del
/// documento (4:3), la de omisión; la única más baja, 4:5, va al final, justo antes de volver a ella.
nonisolated enum AspectRatioOption: String, CyclingOption {
    case film35, academy, imax, apple, golden, digital, vistaVision, film70, cinemascope, cinerama, social

    /// Lado largo entre lado corto. En vertical el lado largo es el alto de la imagen.
    var longToShort: CGFloat {
        switch self {
        case .film35: 4.0 / 3.0
        case .digital: 16.0 / 9.0
        case .academy: 1.37
        case .cinerama: 2.59
        case .cinemascope: 2.35
        case .vistaVision: 1.85
        case .film70: 2.21
        case .imax: 1.43
        case .social: 5.0 / 4.0
        case .apple: 16.0 / 10.0
        case .golden: (1 + sqrt(5)) / 2
        }
    }

    /// La proporción tal como se escribe; no se traduce.
    var ratioText: String {
        switch self {
        case .film35: "4:3"
        case .digital: "16:9"
        case .academy: "1,37:1"
        case .cinerama: "2,59:1"
        case .cinemascope: "2,35:1"
        case .vistaVision: "1,85:1"
        case .film70: "2,21:1"
        case .imax: "1,43:1"
        case .social: "4:5"
        case .apple: "16:10"
        case .golden: "φ"
        }
    }

    var displayName: String {
        switch self {
        case .film35: String(localized: "35 mm")
        case .digital: String(localized: "Digital")
        case .academy: String(localized: "Académico")
        case .cinerama: String(localized: "Tipo Cinerama")
        case .cinemascope: String(localized: "Tipo CinemaScope")
        case .vistaVision: String(localized: "Tipo VistaVision")
        case .film70: String(localized: "70 mm")
        case .imax: String(localized: "Tipo IMAX")
        case .social: String(localized: "Redes")
        case .apple: String(localized: "Apple")
        case .golden: String(localized: "Áurea")
        }
    }
}

// MARK: - Flash

nonisolated enum FlashMode: String, CyclingOption {
    /// Sin luz.
    case off
    /// El sistema decide al disparar o al grabar.
    case automatic
    /// Se enciende solo al hacer la foto o mientras se graba.
    case onCapture
    /// Linterna encendida siempre, aunque no se esté disparando.
    case torch

    var symbolName: String {
        switch self {
        case .off: "bolt.slash"
        case .automatic: "bolt.badge.automatic"
        case .onCapture, .torch: "bolt.fill"
        }
    }

    var tint: IconTint { self == .torch ? .warning : .highlighted }

    var displayName: String {
        switch self {
        case .off: String(localized: "Flash desactivado")
        case .automatic: String(localized: "Flash automático")
        case .onCapture: String(localized: "Flash al disparar")
        case .torch: String(localized: "Linterna siempre encendida")
        }
    }
}

// MARK: - Filtros

/// Filtros fotográficos de Core Image (los de la cámara de Apple), en el orden de la tira.
nonisolated enum CameraFilter: String, CyclingOption {
    case original, chrome, fade, instant, process, transfer, mono, tonal, noir

    /// `nil` = sin filtro.
    var coreImageName: String? {
        switch self {
        case .original: nil
        case .chrome: "CIPhotoEffectChrome"
        case .fade: "CIPhotoEffectFade"
        case .instant: "CIPhotoEffectInstant"
        case .process: "CIPhotoEffectProcess"
        case .transfer: "CIPhotoEffectTransfer"
        case .mono: "CIPhotoEffectMono"
        case .tonal: "CIPhotoEffectTonal"
        case .noir: "CIPhotoEffectNoir"
        }
    }

    var displayName: String {
        switch self {
        case .original: String(localized: "Original")
        case .chrome: String(localized: "Cromo")
        case .fade: String(localized: "Desvaído")
        case .instant: String(localized: "Instantánea")
        case .process: String(localized: "Proceso")
        case .transfer: String(localized: "Transferencia")
        case .mono: String(localized: "Mono")
        case .tonal: String(localized: "Tonal")
        case .noir: String(localized: "Noir")
        }
    }
}

// MARK: - Iconos

nonisolated enum TopBarSymbols {
    static let filters = "camera.filters"
    static let aspectRatio = "sparkles.tv"
    static let livePhotoOn = "livephoto"
    static let livePhotoOff = "livephoto.slash"
    /// Botón izquierdo de la barra inferior (ajustes de captura).
    static let captureSettings = "inset.filled.rectangle.and.person"
    /// Mientras se graba, el botón de ajustes de captura pausa la grabación (diseño v2, `Record-recording.pxd`: 􀊆).
    static let pauseRecording = "pause.fill"
}
