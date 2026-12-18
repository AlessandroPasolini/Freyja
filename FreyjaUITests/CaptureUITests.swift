import XCTest

/// Selector Foto/Vídeo y grabación, con la foto del documento de fondo (no se guarda nada).
final class CaptureUITests: CameraScreenTestCase {
    @MainActor
    func testVideoModeRecordsAndStops() {
        let video = app.buttons["Vídeo"]
        XCTAssertTrue(video.waitForExistence(timeout: 5))
        video.tap()
        control("shutter").tap()
        XCTAssertTrue(control("recordingIndicator").waitForExistence(timeout: 5))
        control("shutter").tap()
        XCTAssertFalse(control("recordingIndicator").waitForExistence(timeout: 1))
    }
}
