import CoreGraphics
import Foundation
import Testing
@testable import Freyja

/// Opciones de la barra superior: cada botón recorre sus opciones en orden, cambia de símbolo y se enciende fuera de la
/// opción por omisión; la cuadrícula y Live Photo se recuerdan.
@MainActor
@Suite("Opciones de la barra superior", .tags(.interaction))
struct TopBarOptionTests {
    @Test func everyCyclingButtonWrapsAroundInOrder() {
        let (model, _) = makeInteractionModel()
        let grid = (0...GridMode.allCases.count).map { _ in
            defer { model.topBarButtonReleased(.grid) }
            return model.gridMode
        }
        #expect(grid == GridMode.allCases + [.none])
        let ratios = (0...AspectRatioOption.allCases.count).map { _ in
            defer { model.topBarButtonReleased(.aspectRatio) }
            return model.aspectRatio
        }
        #expect(ratios == AspectRatioOption.allCases + [.film35])
    }

    /// De la de omisión hacia arriba, cada proporción es más alta que la anterior y la del teléfono se cruza una sola vez;
    /// la única más baja que la de omisión cierra el ciclo, al lado de ella.
    @Test func aspectRatiosGoFromTheLeastToTheMostVertical() {
        let all = AspectRatioOption.allCases
        #expect(all.first == .film35, "empieza por la de omisión")
        let rising = all.dropLast().map(\.longToShort)
        #expect(rising == rising.sorted(), "de menos a más alta: \(rising)")
        let phone = CameraStyleSheet.canvasSize.height / CameraStyleSheet.canvasSize.width
        let crossings = zip(rising, rising.dropFirst()).filter { ($0 < phone) != ($1 < phone) }.count
        #expect(crossings == 1)
        let last = all[all.count - 1].longToShort
        #expect(last < all[0].longToShort && all.allSatisfy { $0.longToShort >= last }, "la más baja cierra el ciclo")
    }

    @Test func iconsChangeToTheSymbolOfEachOption() {
        let (model, clock) = makeInteractionModel()
        let symbols = { model.sceneState(at: clock.now).iconSymbols }
        #expect(symbols()[.flash] == "bolt.slash")
        #expect(symbols()[.cameraModes] == "inset.filled.rectangle.and.person")
        model.topBarButtonReleased(.flash)
        #expect(symbols()[.flash] == "bolt.badge.automatic")
        model.topBarButtonReleased(.grid)
        model.topBarButtonReleased(.grid)
        #expect(symbols()[.grid] == "squareshape.split.3x3")
        model.topBarButtonReleased(.livePhoto)
        #expect(symbols()[.livePhoto] == "livephoto.slash")
        #expect(!model.isHighlighted(.livePhoto), "Live Photo no se colorea")
    }

    @Test func torchModeLightsUpRed() {
        let (model, clock) = makeInteractionModel()
        let capture = RecordingCapture()
        model.capture = capture
        for _ in 0..<3 { model.topBarButtonReleased(.flash) }
        #expect(model.flashMode == .torch)
        #expect(model.sceneState(at: clock.now).tint(of: .flash) == .warning)
        #expect(capture.events.last == "flash torch")
    }

    @Test func gridAndLivePhotoAreRememberedButStartAsDefaultTheFirstTime() throws {
        let suite = "FreyjaTests.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let first = CameraInteractionModel(preferences: preferences)
        #expect(first.gridMode == .none && first.isLivePhotoOn)
        first.topBarButtonReleased(.grid)
        first.topBarButtonReleased(.livePhoto)
        let second = CameraInteractionModel(preferences: preferences)
        #expect(second.gridMode == .thirds)
        #expect(!second.isLivePhotoOn)
    }

    @Test func rawDisablesFiltersAndTheirEffect() {
        let (model, clock) = makeInteractionModel()
        model.topBarButtonReleased(.filters)
        #expect(model.isFilterStripShown)
        model.selectFilter(.noir)
        #expect(model.isHighlighted(.filters))
        #expect(model.sceneState(at: clock.now).previewFilter == .noir)
        model.setCaptureFormat(.raw)
        #expect(!model.isFilterStripShown)
        #expect(model.effectiveFilter == .original && !model.isHighlighted(.filters))
        #expect(model.sceneState(at: clock.now).disabledIcons == [.filters])
        model.topBarButtonReleased(.filters)
        #expect(!model.isFilterStripShown, "con RAW el botón no hace nada")
        model.setCaptureFormat(.heif)
        #expect(model.effectiveFilter == .noir, "al salir de RAW vuelve el filtro elegido")
    }

    @Test func aspectRatioMovesTheFrameAnimatedAndTellsTheCamera() {
        let (model, clock) = makeInteractionModel()
        let capture = RecordingCapture()
        model.capture = capture
        #expect(model.sceneState(at: clock.now).captureFrame == CaptureFrameGeometry.documentFrame)
        model.topBarButtonReleased(.aspectRatio)
        let target = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.academy.longToShort)
        let halfway = model.sceneState(at: clock.now + CameraMotionTokens.aspectRatioChange.duration / 2).captureFrame ?? .zero
        #expect(halfway.height > CaptureFrameGeometry.documentFrame.height && halfway.height < target.height)
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.aspectRatioChange.duration).captureFrame == target)
        #expect(capture.events.last == "look original \(AspectRatioOption.academy.longToShort)")
    }

    @Test func reduceMotionChangesTheFrameAtOnce() {
        let (model, clock) = makeInteractionModel(reduceMotion: true)
        model.topBarButtonReleased(.aspectRatio)
        #expect(model.sceneState(at: clock.now).captureFrame == CaptureFrameGeometry.frame(longToShort: AspectRatioOption.academy.longToShort))
    }

    @Test func recordingWithoutMicrophoneWarnsButStillRecords() {
        let (model, _) = makeInteractionModel()
        let capture = RecordingCapture()
        capture.canRecordAudio = false
        model.capture = capture
        model.setCaptureMode(.video)
        model.shutterReleased()
        #expect(model.isRecording)
        #expect(model.microphoneWarning == 1)
        model.shutterReleased()
        capture.canRecordAudio = true
        model.shutterReleased()
        #expect(model.microphoneWarning == 1, "con micrófono no avisa")
    }

    @Test func locationIsOffUntilTurnedOnExplicitly() {
        let (model, _) = makeInteractionModel()
        let capture = RecordingCapture()
        model.capture = capture
        #expect(!model.captureSettings.tagsLocation)
        #expect(!capture.events.contains { $0.hasPrefix("location") }, "al conectar no se toca la ubicación ni se pide permiso")
        model.setLocationTagging(true)
        #expect(model.captureSettings.tagsLocation)
        #expect(capture.events.last == "location true")
    }

    @Test func videoModeCrossfadesToTheRecordButton() {
        let (model, clock) = makeInteractionModel()
        model.setCaptureMode(.video)
        let halfway = model.sceneState(at: clock.now + CameraMotionTokens.recordButtonCrossfade.duration / 2).recordButtonAmount
        #expect(halfway > 0 && halfway < 1)
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.recordButtonCrossfade.duration).recordButtonAmount == 1)
    }
}
