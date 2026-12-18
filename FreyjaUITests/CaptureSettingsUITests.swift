import XCTest

/// Ajustes de captura: el botón izquierdo de la barra inferior abre el popover; tocar fuera lo cierra.
final class CaptureSettingsUITests: CameraScreenTestCase {
    @MainActor
    func testPopoverOpensFromTheLeftButtonAndClosesOutside() {
        control("cameraModes").tap()
        let popover = control("captureSettings")
        XCTAssertTrue(popover.waitForExistence(timeout: 5))
        for identifier in ["captureFormat", "captureContainer", "captureExtraOption", "captureCompression"] {
            XCTAssertTrue(control(identifier).exists, "falta camera.\(identifier)")
        }
        XCTAssertTrue(control("captureCompression").isEnabled)

        // RAW apaga la compresión
        control("captureFormat").tap()
        app.buttons["RAW"].firstMatch.tap()
        XCTAssertEqual(control("captureFormat").value as? String, "RAW")
        XCTAssertFalse(control("captureCompression").isEnabled)

        // Arriba, fuera del globo
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(popover.waitForNonExistence(timeout: 5))
    }

    /// El selector Foto/Vídeo queda a la misma distancia del borde de la píldora por los cuatro lados.
    @MainActor
    func testCaptureModePickerHasEqualInsets() {
        let picker = control("captureMode")
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let scale = app.windows.firstMatch.frame.width / 720
        // Píldora de cristal de Cámara copia.pxd, en puntos de diseño
        let pill = CGRect(x: 210 * scale, y: 1417.5 * scale, width: 300 * scale, height: 90 * scale)
        let frame = picker.frame
        let insets = [frame.minX - pill.minX, pill.maxX - frame.maxX, frame.minY - pill.minY, pill.maxY - frame.maxY]
        for inset in insets {
            XCTAssertEqual(inset, insets[0], accuracy: 1, "márgenes \(insets)")
        }
    }
}
