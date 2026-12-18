import CoreGraphics
import Foundation

/// Elementos pulsables de la pantalla. El obturador hace fotos o graba vídeo; los iconos de la barra superior se encienden
/// y se apagan; la píldora de cristal es el fondo del selector Foto/Vídeo.
nonisolated enum CameraControl: String, CaseIterable, Sendable {
    case filters, grid, aspectRatio, flash, livePhoto
    case cameraModes, shutter, settings
    case gallery, captureMode, switchCamera

    static let minimumHitSize: CGFloat = 44

    /// En el idioma del dispositivo (Localizable.xcstrings).
    var accessibilityLabel: String {
        switch self {
        case .filters: String(localized: "Filtros")
        case .grid: String(localized: "Cuadrícula")
        case .aspectRatio: String(localized: "Proporción")
        case .flash: String(localized: "Flash")
        case .livePhoto: String(localized: "Live Photo")
        case .cameraModes: String(localized: "Ajustes de captura")
        case .shutter: String(localized: "Hacer foto")
        case .settings: String(localized: "Ajustes")
        case .gallery: String(localized: "Galería")
        case .captureMode: String(localized: "Modo de captura")
        case .switchCamera: String(localized: "Cambiar de cámara")
        }
    }

    /// Botones de la barra superior: cada pulsación pasa a su siguiente opción (o abre los filtros) y se encienden fuera
    /// de su opción por omisión.
    var isToggle: Bool {
        switch self {
        case .filters, .grid, .aspectRatio, .flash, .livePhoto: true
        default: false
        }
    }

    var glassControl: GlassControlName? {
        switch self {
        case .cameraModes: .buttonLeft
        case .settings: .buttonRight
        case .switchCamera: .buttonSwitch
        case .gallery: .gallery
        case .captureMode: .zoomPill
        default: nil
        }
    }

    var icon: ShapeTag? {
        switch self {
        case .filters: .iconFilters
        case .grid: .iconGrid
        case .aspectRatio: .iconAspectRatio
        case .flash: .iconFlash
        case .livePhoto: .iconLivePhoto
        case .cameraModes: .iconCameraModes
        case .settings: .iconSettings
        case .switchCamera: .iconSwitchCamera
        default: nil
        }
    }

    /// Forma que define el área visible del control (y su centro de escala).
    var visualShape: ShapeTag {
        switch self {
        case .shutter: .shutterRim
        case .gallery: .galleryBase
        case .captureMode: .glassPillBase
        case .cameraModes: .glassButtonLeftBase
        case .settings: .glassButtonRightBase
        case .switchCamera: .glassButtonSwitchBase
        default: icon ?? .shutterRim
        }
    }

    var visualFrame: CGRect { CameraShapes[visualShape].bounds }

    var hitFrame: CGRect {
        let frame = visualFrame
        let width = max(frame.width, Self.minimumHitSize)
        let height = max(frame.height, Self.minimumHitSize)
        return CGRect(x: frame.midX - width / 2, y: frame.midY - height / 2, width: width, height: height)
    }

    var pressFeedback: PressFeedbackToken {
        switch self {
        case .shutter: CameraMotionTokens.shutterPress
        case _ where isToggle: CameraMotionTokens.iconPress
        default: CameraMotionTokens.glassPress
        }
    }
}
