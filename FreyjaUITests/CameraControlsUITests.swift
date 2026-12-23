import XCTest

/// Todos los controles están al alcance y responden sin sacar al usuario de la pantalla.
final class CameraControlsUITests: CameraScreenTestCase {
    @MainActor
    func testEveryControlIsReachable() {
        for identifier in ["filters", "grid", "aspectRatio", "flash", "livePhoto", "cameraModes", "shutter", "settings", "gallery", "captureMode", "switchCamera"] {
            XCTAssertTrue(control(identifier).waitForExistence(timeout: 5), identifier)
        }
    }

    @MainActor
    func testLaunchCoverSlidesAwayWithoutACameraToWaitFor() {
        // Sin cámara no hay permiso que esperar: la cortina sale sola
        XCTAssertTrue(control("launchCover").waitForNonExistence(timeout: 3))
        XCTAssertTrue(control("shutter").exists)
    }

    @MainActor
    func testControlsRespondWithoutLeavingTheScreen() {
        control("shutter").tap()
        control("switchCamera").tap()
        XCTAssertTrue(control("shutter").exists)
    }

    @MainActor
    func testTopIconsToggle() {
        let flash = control("flash")
        XCTAssertTrue(flash.waitForExistence(timeout: 5))
        XCTAssertEqual(flash.value as? String, "Flash desactivado")
        flash.tap()
        XCTAssertEqual(flash.value as? String, "Flash automático")
        for _ in 0..<3 { flash.tap() }
        XCTAssertEqual(flash.value as? String, "Flash desactivado", "tras la última opción vuelve a la primera")
    }

    @MainActor
    func testFiltersOpenTheirStripAndApplyAFilter() {
        control("filters").tap()
        XCTAssertTrue(control("filterStrip").waitForExistence(timeout: 2))
        XCTAssertFalse(control("shutter").exists, "el selector ocupa la barra inferior")
        control("filterCarousel").swipeLeft()
        // El filtro se aplica al soltar el carrusel, y XCTest puede leer el valor antes de que llegue
        let filterChanged = expectation(for: NSPredicate(format: "value != %@", "Original"), evaluatedWith: control("filters"))
        wait(for: [filterChanged], timeout: 3)
        control("filterBack").tap()
        XCTAssertTrue(control("filterStrip").waitForNonExistence(timeout: 2))
    }
}
