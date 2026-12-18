import Foundation
import Testing
@testable import Freyja

/// Fotos, vídeo y zoom contra una captura simulada.
@MainActor
@Suite("Captura y zoom", .tags(.interaction))
struct CaptureTests {
    /// Lo que recibe una cámara al conectarse: las opciones de la barra superior por omisión.
    private static let connectionEvents = ["flash off", "live true", "look original \(AspectRatioOption.film35.longToShort)"]

    @Test func shutterTakesAPhotoUprightForTheCurrentOrientation() {
        let (model, _) = makeInteractionModel()
        let capture = RecordingCapture()
        model.capture = capture
        model.shutterReleased()
        model.deviceRotated(toClockwiseDegrees: 90)
        model.shutterReleased()
        #expect(capture.events == Self.connectionEvents + ["photo 90", "photo 0"])
    }

    @Test func videoModeStartsAndStopsRecording() {
        let (model, _) = makeInteractionModel()
        let capture = RecordingCapture()
        model.capture = capture
        model.setCaptureMode(.video)
        #expect(model.hapticCue?.token == CameraMotionTokens.captureModeHaptic)
        model.shutterReleased()
        #expect(model.isRecording)
        model.setCaptureMode(.photo)
        #expect(model.captureMode == .video, "no cambia de modo mientras graba")
        model.shutterReleased()
        #expect(!model.isRecording)
        #expect(capture.events == Self.connectionEvents + ["mode video", "start 90", "stop"])
    }

    /// Diseño v2: grabando, el botón de ajustes de captura pausa y reanuda; en pausa se enciende y el tiempo no avanza.
    @Test func theCaptureSettingsButtonPausesTheRecording() {
        let (model, _) = makeInteractionModel()
        let capture = RecordingCapture()
        model.capture = capture
        model.setCaptureMode(.video)
        #expect(model.symbolName(of: .cameraModes) == TopBarSymbols.captureSettings)
        model.toggleRecordingPause()
        #expect(!model.isRecordingPaused, "sin grabación no hay nada que pausar")
        model.shutterReleased()
        #expect(model.symbolName(of: .cameraModes) == TopBarSymbols.pauseRecording)
        model.toggleRecordingPause()
        #expect(model.isRecordingPaused && model.isHighlighted(.cameraModes))
        #expect(!model.isCaptureSettingsShown)
        let pausedAt = Date()
        let elapsedWhilePaused = model.recordingElapsed(at: pausedAt.addingTimeInterval(30)) - model.recordingElapsed(at: pausedAt)
        #expect(abs(elapsedWhilePaused) < 0.001, "la pausa no cuenta")
        model.toggleRecordingPause()
        #expect(!model.isRecordingPaused)
        model.toggleRecordingPause()
        model.shutterReleased()
        #expect(!model.isRecording && !model.isRecordingPaused && !model.isHighlighted(.cameraModes))
        #expect(capture.events == Self.connectionEvents + ["mode video", "start 90", "pause", "resume", "pause", "stop"])
    }

    @Test func pinchZoomsWithinTheLensLimits() {
        let (model, _) = makeInteractionModel()
        model.pinchChanged(magnification: 2)
        #expect(model.zoomFactor == 2)
        model.pinchChanged(magnification: 100)
        #expect(Double(model.zoomFactor) == model.lensLayout.maximumZoom)
        model.pinchEnded()
        model.pinchChanged(magnification: 0.01)
        #expect(Double(model.zoomFactor) == model.lensLayout.minimumZoom, "hasta el ultra gran angular, 0,5×")
    }

    /// Sin ultra gran angular el zoom no baja de 1×.
    @Test func theLensLayoutFromTheCameraLimitsTheZoom() {
        let (model, _) = makeInteractionModel()
        model.pinchChanged(magnification: 0.5)
        model.pinchEnded()
        model.setLensLayout(.make(hasUltraWide: false, telephotoZoom: nil, maximumZoom: 6))
        #expect(model.zoomFactor == 1)
        model.pinchChanged(magnification: 100)
        #expect(model.zoomFactor == 6)
    }

    @Test func theZoomDialAppearsWhilePinchingAndCarriesTheZoom() {
        let (model, clock) = makeInteractionModel()
        #expect(!model.sceneState(at: clock.now).isDialVisible, "escondida hasta que se hace zoom")
        model.pinchChanged(magnification: 1.5)
        clock.now += CameraMotionTokens.dialAppear.duration
        let state = model.sceneState(at: clock.now)
        #expect(state.isDialVisible && state.dialPresentation == 1)
        #expect(state.zoomDial == ZoomDialState(zoom: 1.5, layout: model.lensLayout))
        model.hideZoomDial()
        #expect(model.isZoomDialShown, "no se va mientras dura el pellizco")
        model.pinchEnded()
        model.hideZoomDial()
        clock.now += CameraMotionTokens.dialDisappear.duration
        #expect(!model.sceneState(at: clock.now).isDialVisible)
    }

    @Test func withReduceMotionTheZoomDialFadesInPlace() {
        let (model, clock) = makeInteractionModel(reduceMotion: true)
        model.pinchChanged(magnification: 1.5)
        let start = model.sceneState(at: clock.now)
        #expect(start.dialPresentation == 1 && start.dialOpacity == 0)
        clock.now += CameraMotionTokens.dialCrossfade.duration
        #expect(model.sceneState(at: clock.now).dialOpacity == 1)
    }

    /// Arrastrar a la derecha trae los zooms menores al centro; al soltar cerca de una lente se asienta en ella.
    @Test func draggingTheDialTurnsTheScaleAndSnapsToALens() {
        let (model, _) = makeInteractionModel()
        let capture = RecordingCapture()
        model.capture = capture
        let radius = LensDialGeometry.dragRadius(track: CameraStyleSheet.lensDialTrack)
        let pointsPerDegree = radius * .pi / 180
        // Una duplicación hacia la izquierda: de 1× a 2×, con el toque de la lente al llegar
        model.zoomDialDragChanged(translationX: CGFloat(-CameraMotionTokens.zoomDialDegreesPerDoubling * pointsPerDegree))
        #expect(abs(model.zoomFactor - 2) < 1e-9)
        #expect(model.hapticCue?.token == CameraMotionTokens.lensStopHaptic)
        model.zoomDialDragEnded()
        // Un grado más allá del 2× se queda en 2× al soltar
        model.zoomDialDragChanged(translationX: CGFloat(-pointsPerDegree))
        #expect(model.zoomFactor > 2)
        model.zoomDialDragEnded()
        #expect(model.zoomFactor == 2)
        #expect(capture.events.last == "zoom 2.0")
    }

    @Test func voiceOverStepsFromLensToLens() {
        let (model, _) = makeInteractionModel()
        model.stepZoomToLens(upward: true)
        #expect(model.zoomFactor == 2)
        model.stepZoomToLens(upward: true)
        #expect(model.zoomFactor == 5)
        model.stepZoomToLens(upward: true)
        #expect(Double(model.zoomFactor) == model.lensLayout.maximumZoom)
        model.stepZoomToLens(upward: false)
        model.stepZoomToLens(upward: false)
        model.stepZoomToLens(upward: false)
        model.stepZoomToLens(upward: false)
        #expect(model.zoomFactor == 0.5)
    }
}
