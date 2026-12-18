import Foundation
import Testing
@testable import Freyja

/// Iconos de la barra superior: se encienden en amarillo y giran con el teléfono (recorridos 2 y de orientación).
@MainActor
@Suite("Iconos de la barra superior", .tags(.interaction))
struct TopIconTests {
    @Test func topIconsTurnYellowAwayFromTheirDefaultAndBack() {
        let (model, clock) = makeInteractionModel()
        model.topBarButtonReleased(.flash)
        #expect(model.flashMode == .automatic)
        #expect(model.isHighlighted(.flash))
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.iconToggle.duration).activeAmount(of: .flash) == 1)
        for _ in 1..<FlashMode.allCases.count { model.topBarButtonReleased(.flash) }
        #expect(model.flashMode == .off, "tras la última opción vuelve a la primera")
        clock.now += 1
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.iconToggle.duration).activeAmount(of: .flash) == 0)
        model.topBarButtonReleased(.shutter)
        #expect(!model.isHighlighted(.shutter), "solo los botones de la barra superior se encienden")
    }

    @Test func iconsStartUprightInPortraitAndFollowTheDevice() {
        let (model, clock) = makeInteractionModel()
        let portrait = -CameraMotionTokens.documentIconRotationDegrees
        #expect(model.sceneState(at: clock.now).iconRotationDegrees == portrait)
        model.deviceRotated(toClockwiseDegrees: 90)
        let halfway = model.sceneState(at: clock.now + CameraMotionTokens.iconRotation.duration / 2).iconRotationDegrees
        #expect(halfway > portrait && halfway < 0, "gira animado")
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.iconRotation.duration).iconRotationDegrees == 0,
                "girado a la izquierda, como en el documento")
    }

    @Test func reduceMotionFadesTheIconsInsteadOfTurning() {
        let (model, clock) = makeInteractionModel(reduceMotion: true)
        model.deviceRotated(toClockwiseDegrees: -90)
        let state = model.sceneState(at: clock.now + CameraMotionTokens.iconOrientationFade.duration / 2)
        #expect(state.iconRotationDegrees == -CameraMotionTokens.documentIconRotationDegrees, "no gira mientras se desvanece")
        #expect(state.iconOpacity > 0 && state.iconOpacity < 1)
    }
}
