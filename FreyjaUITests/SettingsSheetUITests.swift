import XCTest

/// Hoja de ajustes: se abre desde su botón, macro y nivel son interruptores, obturación abre su panel y se cierra arrastrando el asa.
final class SettingsSheetUITests: CameraScreenTestCase {
    @MainActor
    func testSettingsSheetOpensTogglesAndCloses() {
        control("settings").tap()
        // Macro: un interruptor que empieza apagado
        let option = control("settingsOption7")
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertEqual(option.label, "Macro")
        XCTAssertEqual(option.value as? String, "Desactivado")
        option.tap()
        XCTAssertEqual(option.value as? String, "Activado")
        // Arrastre explícito y largo: `swipeDown()` es corto y a veces no pasa el umbral de cierre, lo que hacía la prueba inestable
        let grabber = control("settingsGrabber").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grabber.press(forDuration: 0.05, thenDragTo: grabber.withOffset(CGVector(dx: 0, dy: 500)))
        XCTAssertTrue(control("shutter").waitForExistence(timeout: 5), "al cerrar la hoja vuelven los controles de cámara")
    }

    /// La primera opción abre el panel de obturación en la barra inferior; volver regresa a la hoja.
    @MainActor
    func testShutterOptionOpensItsPanelAndGoesBack() {
        control("settings").tap()
        let option = control("settingsOption0")
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertEqual(option.label, "Obturación")
        option.tap()
        XCTAssertTrue(control("parameterPanel").waitForExistence(timeout: 5))
        let lock = control("parameterLock")
        XCTAssertEqual(lock.value as? String, "Desactivado")
        lock.tap()
        XCTAssertEqual(lock.value as? String, "Activado")
        XCTAssertFalse(control("parameterChip0").isEnabled, "bloqueado, los botones centrales no se pueden tocar")
        control("parameterBack").tap()
        XCTAssertTrue(control("settingsOption0").waitForExistence(timeout: 5), "volver abre otra vez la hoja")
    }

    /// ISO: el segmentado mezcla un modo (Auto) con referencias (100, 400, 800). Enseña dos opciones y se desplaza al
    /// elegir la segunda; doble toque sobre la rueda restablece (diseño v2, Config).
    @MainActor
    func testIsoPanelSegmentedAndReset() {
        control("settings").tap()
        let option = control("settingsOption2")
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        XCTAssertTrue(control("parameterPanel").waitForExistence(timeout: 5))
        XCTAssertFalse(control("parameterChip2").exists, "con cuatro opciones solo se ven dos")
        control("parameterChip1").tap()
        let next = control("parameterChip2")
        XCTAssertTrue(next.waitForExistence(timeout: 5), "al elegir la segunda aparece la siguiente")
        next.tap()
        let scale = control("parameterScale")
        XCTAssertEqual(scale.value as? String, "400")
        scale.doubleTap()
        XCTAssertNotEqual(scale.value as? String, "400", "doble toque sobre la rueda restablece")
    }
}
