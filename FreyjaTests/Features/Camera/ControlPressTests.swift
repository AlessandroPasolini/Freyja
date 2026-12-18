import Foundation
import Testing
@testable import Freyja

/// Recorrido 2: lo que pasa al tocar y soltar un control.
@MainActor
@Suite("Pulsación de controles", .tags(.interaction))
struct ControlPressTests {
    @Test func pressingTheShutterDarkensWithoutResizing() {
        #expect(CameraControl.shutter.pressFeedback.scale == 1)
        #expect(CameraControl.shutter.pressFeedback.darkening > 0)
        for control in CameraControl.allCases where control.isToggle {
            #expect(control.pressFeedback.scale == 1 && control.pressFeedback.opacity == 1, "\(control) solo se oscurece")
            #expect(control.pressFeedback.darkening > 0)
        }
    }

    @Test func pressingAnimatesAndReleasingReturns() {
        let (model, clock) = makeInteractionModel()
        model.setPressed(true, control: .shutter)
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.pressIn.duration).pressAmount(of: .shutter) == 1)
        clock.now += 1
        model.setPressed(false, control: .shutter)
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.pressOut.duration).pressAmount(of: .shutter) == 0)
    }

    @Test func touchDownRespondsOnceAndTheShutterOnRelease() {
        let (model, _) = makeInteractionModel()
        model.setPressed(true, control: .switchCamera)
        let first = model.hapticCue
        #expect(first?.token == CameraMotionTokens.touchDownHaptic)
        model.setPressed(true, control: .switchCamera)
        #expect(model.hapticCue == first, "los cambios de un arrastre no repiten la respuesta")
        model.setPressed(true, control: .shutter)
        #expect(model.hapticCue == first, "el obturador no responde al tocar")
        model.shutterReleased()
        #expect(model.hapticCue?.token == CameraMotionTokens.shutterHaptic)
    }
}
