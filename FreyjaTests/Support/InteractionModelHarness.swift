import CoreGraphics
import Foundation
@testable import Freyja

/// Reloj que solo avanza a mano, para leer una animación en un instante exacto.
final class TestClock {
    var now: TimeInterval = 100
}

/// Captura simulada: anota cada orden en el orden en que llega, sin cámara ni permisos.
final class RecordingCapture: MediaCapturing {
    private(set) var events: [String] = []
    func setCaptureMode(_ mode: CaptureMode) { events.append("mode \(mode.rawValue)") }
    func setZoomFactor(_ factor: CGFloat) { events.append("zoom \(factor)") }
    func capturePhoto(rotationAngle: CGFloat) { events.append("photo \(Int(rotationAngle))") }
    func startRecording(rotationAngle: CGFloat) { events.append("start \(Int(rotationAngle))") }
    func stopRecording() { events.append("stop") }
    func setRecordingPaused(_ isPaused: Bool) { events.append(isPaused ? "pause" : "resume") }
    func setFlashMode(_ mode: FlashMode) { events.append("flash \(mode.rawValue)") }
    func setLivePhotoEnabled(_ isEnabled: Bool) { events.append("live \(isEnabled)") }
    func setOutputLook(_ look: OutputLook) { events.append("look \(look.filter.rawValue) \(look.longToShort)") }
    func setLocationTaggingEnabled(_ isEnabled: Bool) { events.append("location \(isEnabled)") }
    var canRecordAudio = true
}

/// Modelo de interacción conectado a un reloj manual.
@MainActor
func makeInteractionModel(reduceMotion: Bool = false) -> (CameraInteractionModel, TestClock) {
    let clock = TestClock()
    // Preferencias propias de cada prueba: la cuadrícula y Live Photo empiezan como la primera vez
    let model = CameraInteractionModel(preferences: UserDefaults(suiteName: "FreyjaTests.\(UUID().uuidString)") ?? .standard)
    model.clock = { clock.now }
    model.reduceMotion = reduceMotion
    return (model, clock)
}
