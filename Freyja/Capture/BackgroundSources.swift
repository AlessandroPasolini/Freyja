import CoreImage
import Foundation

/// Fondo colocado en el espacio de píxeles del lienzo (y hacia arriba). Puede exceder el lienzo:
/// el cristal esmerilado desenfoca la imagen completa antes de recortar, como en el documento.
nonisolated protocol BackgroundSource: AnyObject {
    /// `captureFrame`: la toma en puntos de diseño. Lo que cae dentro es exactamente lo que se guardará.
    func backgroundImage(for space: DesignSpace, captureFrame: CGRect) -> CIImage?
    /// Cambia con cada fotograma nuevo; `nil` si la fuente no lo sabe, y entonces el render compone siempre.
    var frameSerial: UInt64? { get }
}

nonisolated extension BackgroundSource {
    var frameSerial: UInt64? { nil }
}

/// Qué alimenta la pantalla. El fondo es siempre la cámara; sin fotogramas (simulador, sin permiso) se ve negro.
enum BackgroundSourceKind: String, Hashable {
    /// Cámara trasera de fondo y última foto de la fototeca en la miniatura de la galería.
    case camera
    /// Sin cámara ni fototeca: fondo negro y miniatura vacía, sin pedir permisos. Para las pruebas de interfaz.
    case none

    /// `-FreyjaBackground none` en los argumentos de lanzamiento evita la cámara y la fototeca (pruebas de interfaz).
    static var launchPreference: BackgroundSourceKind {
        UserDefaults.standard.string(forKey: "FreyjaBackground").flatMap(BackgroundSourceKind.init(rawValue:)) ?? .camera
    }
}
