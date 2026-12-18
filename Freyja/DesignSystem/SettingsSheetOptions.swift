import CoreGraphics
import Foundation

/// Lo que la app dibuja en el sitio del glifo de una opción de la hoja de ajustes.
nonisolated enum SettingsOptionGlyph: Hashable, Sendable {
    /// SF Symbols por orden de preferencia: se dibuja el primero que exista en el sistema. Así se puede pedir un símbolo
    /// que aún no está en todas las versiones sin quedarse sin icono.
    case symbol([String])
    /// Un texto en lugar de un símbolo (ISO), con la fuente del sistema delgada y tracking amplio.
    case text(String)
}

/// Las nueve opciones de la hoja de ajustes, en orden de lectura (de izquierda a derecha y de arriba abajo) sobre la
/// rejilla de 3 × 3 de CámaraMenú.pxd.
nonisolated enum SettingsSheetOption: Int, CaseIterable, Sendable {
    /// `depth` es el panel «Enfoque» (antes «Profundidad»; A4): controla la distancia de enfoque, no la profundidad de campo.
    case shutter, whiteBalance, iso, depth, tint, exposureCompensation, aperture, macro, level

    /// Nombre de la opción en el idioma del dispositivo; la hoja lo escribe en mayúsculas.
    var title: String {
        switch self {
        case .shutter: String(localized: "Obturación")
        case .whiteBalance: String(localized: "Balance de blancos")
        case .iso: String(localized: "ISO")
        case .depth: String(localized: "Enfoque")
        case .tint: String(localized: "Tinte")
        case .exposureCompensation: String(localized: "Compensación")
        case .aperture: String(localized: "Apertura")
        case .macro: String(localized: "Macro")
        case .level: String(localized: "Nivel")
        }
    }

    /// Macro y nivel se encienden y se apagan; el resto abre su panel de parámetro.
    var isToggle: Bool { self == .macro || self == .level }

    var opensPanel: Bool { !isToggle }

    /// Los interruptores empiezan apagados.
    var isOnByDefault: Bool { false }

    /// `camera.aperture.closed`, `camera.aperture.open` y `circle.dotted.and.line.horizontal` no existen en SF Symbols de
    /// iOS 27: se piden primero y, mientras falten, se usa el más parecido que sí existe.
    func glyph(isOn: Bool) -> SettingsOptionGlyph {
        switch self {
        case .shutter: .symbol(["camera.aperture.closed", "timer"])
        case .whiteBalance: .symbol(["sun.dust.fill"])
        case .iso: .text("ISO")
        case .depth: .symbol(["scope"])
        case .tint: .symbol(["swirl.circle.righthalf.filled"])
        case .exposureCompensation: .symbol(["circle.lefthalf.filled.righthalf.striped.horizontal"])
        case .aperture: .symbol(["camera.aperture.open", "camera.aperture"])
        case .macro: .symbol([isOn ? "camera.macro" : "camera.macro.slash"])
        case .level: .symbol(["circle.dotted.and.line.horizontal", "circle.and.line.horizontal"])
        }
    }
}
