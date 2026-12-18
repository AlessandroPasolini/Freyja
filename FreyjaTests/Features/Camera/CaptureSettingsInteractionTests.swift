import Foundation
import Testing
@testable import Freyja

/// Recorrido 7: el popover «Ajustes de captura» del botón izquierdo de la barra inferior.
@MainActor
@Suite("Ajustes de captura", .tags(.interaction))
struct CaptureSettingsInteractionTests {
    @Test func buttonTogglesThePopover() {
        let (model, _) = makeInteractionModel()
        #expect(!model.isCaptureSettingsShown)
        model.toggleCaptureSettings()
        #expect(model.isCaptureSettingsShown)
        model.toggleCaptureSettings()
        #expect(!model.isCaptureSettingsShown)
    }

    @Test func neverSharesTheScreenWithTheSettingsSheet() {
        let (model, _) = makeInteractionModel()
        model.showCaptureSettings()
        model.showSettingsSheet()
        #expect(!model.isCaptureSettingsShown, "abrir la hoja cierra el popover")
        model.showCaptureSettings()
        #expect(!model.isCaptureSettingsShown, "con la hoja abierta no se abre")
    }

    @Test func rawFormatTurnsCompressionOff() {
        let (model, _) = makeInteractionModel()
        #expect(model.captureSettings.format.allowsCompression)
        model.setCaptureFormat(.raw)
        #expect(!model.captureSettings.format.allowsCompression)
        let before = model.captureSettings.compression
        model.setCompression(0.2)
        #expect(model.captureSettings.compression == before, "en RAW el control está apagado")
        model.setCaptureFormat(.jpeg)
        model.setCompression(0.2)
        #expect(model.captureSettings.compression == 0.2)
    }

    /// Diseño v2, Formats: la opción extra solo existe con los formatos que la necesitan.
    @Test func extraOptionsFollowTheFormat() {
        #expect(CaptureFileFormat.raw.extraOptions.isEmpty)
        #expect(CaptureFileFormat.heif.extraOptions == [.compression])
        #expect(CaptureFileFormat.jpeg.extraOptions == [.compression])
    }

    @Test func choosingAnotherValueTicksOnce() {
        let (model, _) = makeInteractionModel()
        model.setCaptureContainer(.dng)
        let cue = model.hapticCue
        #expect(cue?.token == CameraMotionTokens.captureSettingChangeHaptic)
        model.setCaptureContainer(.dng)
        #expect(model.hapticCue == cue, "repetir el mismo valor no suena")
    }

    @Test func compressionTicksOnlyWhenPassingAMark() {
        let (model, _) = makeInteractionModel()
        let steps = Double(CaptureSettingsStyleSheet.compression.tickFractions.count - 1)
        model.setCompression(3.5 / steps)
        let afterJump = model.hapticCue
        #expect(afterJump?.token == CameraMotionTokens.compressionTickHaptic)
        model.setCompression(3.7 / steps)
        #expect(model.hapticCue == afterJump, "entre dos marcas no suena")
        model.setCompression(4.1 / steps)
        #expect(model.hapticCue != afterJump, "al pasar la siguiente marca suena")
        let afterMark = model.hapticCue
        model.setCompression(3.9 / steps)
        #expect(model.hapticCue != afterMark, "también al volver atrás")
    }
}
