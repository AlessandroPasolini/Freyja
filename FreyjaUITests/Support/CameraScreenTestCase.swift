import XCTest

/// Base de las pruebas de interfaz: arranca la app sin cámara ni fototeca, y en español.
class CameraScreenTestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Sin cámara, sin fototeca y sin diálogos de permiso: fondo negro y miniatura de la galería vacía
        app.launchArguments += ["-FreyjaBackground", "none"]
        // Los textos que comprueban las pruebas están en español, aunque el simulador esté en otro idioma
        app.launchArguments += ["-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        // La cuadrícula y Live Photo se recuerdan entre sesiones: cada prueba empieza como la primera vez
        app.launchArguments += ["-FreyjaGridMode", "none", "-FreyjaLivePhoto", "YES"]
        app.launch()
    }

    /// Control por su identificador de accesibilidad, sin el prefijo `camera.`.
    func control(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)["camera.\(identifier)"]
    }
}
