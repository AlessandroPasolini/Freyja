import CoreGraphics
import Testing
@testable import Freyja

/// Los campos analíticos de la hoja de estilos deben dar lo mismo que el renderer de referencia en Python.
@Suite("Tokens frente a Python", .tags(.designTokens))
struct TokenMathTests {
    private let tolerance = 1e-6

    @Test(arguments: ReferenceValues.samples)
    func spotlightGainMatchesReference(sample: ReferenceSample) {
        let gain = CameraStyleSheet.lensDialLight.spotlight.gain(atDesignPoint: sample.point)
        #expect(abs(gain - sample.spotlightGain) < tolerance)
    }

    @Test(arguments: ReferenceValues.samples)
    func lightLeakTintMatchesReference(sample: ReferenceSample) {
        let tint = CameraStyleSheet.shutter.lightLeak.tint(atDesignPoint: sample.point)
        #expect(abs(tint.x - sample.leakTint.x) < tolerance)
        #expect(abs(tint.y - sample.leakTint.y) < tolerance)
        #expect(abs(tint.z - sample.leakTint.z) < tolerance)
    }

    @Test(arguments: ReferenceValues.samples)
    func scrimAlphaMatchesReference(sample: ReferenceSample) {
        let bottom = CameraStyleSheet.scrims[0], top = CameraStyleSheet.scrims[1]
        #expect(abs(bottom.alpha(atDesignY: sample.point.y, bounds: CameraShapes[bottom.mask].bounds) - sample.scrimBottomAlpha) < tolerance)
        #expect(abs(top.alpha(atDesignY: sample.point.y, bounds: CameraShapes[top.mask].bounds) - sample.scrimTopAlpha) < tolerance)
    }

    @Test(arguments: ReferenceValues.samples)
    func tiltShiftMasksMatchReference(sample: ReferenceSample) throws {
        let pill = try #require(firstTiltShift(in: .zoomPill))
        let button = try #require(firstTiltShift(in: .buttonLeft))
        #expect(abs(pill.blurAmount(atDesignPoint: sample.point) - sample.pillRadialTiltShift) < tolerance)
        #expect(abs(button.blurAmount(atDesignPoint: sample.point) - sample.buttonLinearTiltShift) < tolerance)
    }

    @Test(arguments: ReferenceValues.samples)
    func settingsPanelFieldsMatchReference(sample: ReferenceSample) {
        let panel = SettingsSheetStyleSheet.panel
        #expect(abs(panel.offset(atDesignPoint: sample.point) - sample.settingsPanelOffset) < tolerance)
        #expect(abs(panel.gain(atDesignPoint: sample.point) - sample.settingsPanelGain) < tolerance)
    }

    private func firstTiltShift(in control: GlassControlName) -> TiltShiftToken? {
        let recipe = CameraStyleSheet.glassControls.first { $0.name == control }
        for effect in recipe?.layers.first?.effects ?? [] {
            if case .tiltShift(let token) = effect { return token }
        }
        return nil
    }
}
