import Foundation
import Testing
@testable import Freyja

/// Recorrido 12: los paneles de parámetro que abren las opciones de la hoja de ajustes.
@MainActor
@Suite("Paneles de parámetro", .tags(.interaction))
struct ParameterPanelInteractionTests {
    // MARK: - Apertura

    @Test(arguments: SettingsSheetOption.allCases.filter(\.opensPanel))
    func everyParameterOptionOpensItsPanel(option: SettingsSheetOption) {
        let (model, _) = makeInteractionModel()
        model.showSettingsSheet()
        model.toggleOption(option.rawValue)
        #expect(model.shownParameterPanel == option)
        #expect(!model.isSettingsSheetShown, "la hoja se cierra al abrir el panel")
        #expect(model.settingsOptionsOn == SettingsSheetOption.allCases.map(\.isOnByDefault), "no es un interruptor: no cambia nada")
        model.hideParameterPanel(returningToSettings: true)
        #expect(model.shownParameterPanel == nil)
        #expect(model.isSettingsSheetShown, "volver regresa a la hoja")
    }

    @Test func togglesDoNotOpenAPanel() {
        let (model, _) = makeInteractionModel()
        model.showSettingsSheet()
        model.toggleOption(SettingsSheetOption.level.rawValue)
        #expect(model.shownParameterPanel == nil && model.isSettingsSheetShown)
    }

    @Test func otherPanelsCloseTheParameterPanel() {
        let (model, _) = makeInteractionModel()
        model.showParameterPanel(.iso)
        model.showCaptureSettings()
        #expect(model.shownParameterPanel == nil)
        model.hideCaptureSettings()
        model.showParameterPanel(.iso)
        model.showSettingsSheet()
        #expect(model.shownParameterPanel == nil)
    }

    @Test(arguments: SettingsSheetOption.allCases.filter(\.opensPanel))
    func everyPanelStartsAtItsDefaultAndHasChips(option: SettingsSheetOption) {
        let (model, _) = makeInteractionModel()
        let content = model.parameterPanelContent(option)
        #expect(content.isAtDefault && !content.isLocked)
        #expect((2...4).contains(content.chips.count), "de dos a cuatro botones centrales")
        #expect(content.scaleCount > 1 && content.chips.allSatisfy { !$0.text.isEmpty })
        #expect(!content.minimumText.isEmpty && !content.maximumText.isEmpty)
    }

    // MARK: - Escala, −, + y reiniciar

    @Test func theScaleAndStepsSelectAManualValueAndTick() {
        let (model, _) = makeInteractionModel()
        #expect(model.parameterPanelContent(.iso).valueText == "Auto")
        model.stepParameter(.iso, by: 2)
        var content = model.parameterPanelContent(.iso)
        #expect(content.isScaleInEffect && content.valueText == "160")
        #expect(model.hapticCue?.token == CameraMotionTokens.parameterScaleTickHaptic)
        let cue = model.hapticCue
        model.setParameterIndex(content.selectedIndex, for: .iso)
        #expect(model.hapticCue == cue, "sin cambiar de marca no suena")
        model.setParameterIndex(1000, for: .iso)
        content = model.parameterPanelContent(.iso)
        #expect(content.valueText == "6400", "se queda en el extremo")
        model.resetParameter(.iso)
        #expect(model.parameterPanelContent(.iso).isAtDefault)
    }

    @Test func theLockFreezesEverythingButItself() {
        let (model, _) = makeInteractionModel()
        model.toggleParameterLock(.whiteBalance)
        #expect(model.hapticCue?.token == CameraMotionTokens.parameterLockHaptic)
        let before = model.parameterPanelContent(.whiteBalance)
        model.stepParameter(.whiteBalance, by: 1)
        model.selectParameterChip(.reference(0), for: .whiteBalance)
        model.resetParameter(.whiteBalance)
        #expect(model.parameterPanelContent(.whiteBalance) == before)
        #expect(!model.parameterPanelContent(.iso).isLocked, "cada parámetro tiene su propio candado")
        model.toggleParameterLock(.whiteBalance)
        #expect(model.hapticCue?.token == CameraMotionTokens.parameterUnlockHaptic)
    }

    // MARK: - Botones centrales: modos, referencias y estados

    @Test func whiteBalanceChipsAreAModeAndLightReferences() {
        let (model, _) = makeInteractionModel()
        let chips = model.parameterPanelContent(.whiteBalance).chips
        #expect(chips.map(\.isSelected) == [true, false, false, false], "Auto de partida")
        model.selectParameterChip(chips[3].action, for: .whiteBalance)
        let content = model.parameterPanelContent(.whiteBalance)
        #expect(content.valueText == "3200 K", "Tungsteno")
        #expect(content.chips.map(\.isSelected) == [false, false, false, true])
        model.stepParameter(.whiteBalance, by: 1)
        #expect(model.parameterPanelContent(.whiteBalance).chips.allSatisfy { !$0.isSelected }, "fuera de una referencia, ninguna elegida")
        model.selectParameterChip(.mode(.automatic), for: .whiteBalance)
        model.selectParameterChip(.mode(.automatic), for: .whiteBalance)
        #expect(model.parameterPanelContent(.whiteBalance).valueText == "3300 K", "volver a pulsar Auto regresa al valor manual")
    }

    @Test func depthChipsAreFocusModesAndTheScaleIsManualFocus() {
        let (model, _) = makeInteractionModel()
        #expect(model.parameterPanelContent(.depth).valueText == "AF-C")
        model.selectParameterChip(.mode(.autofocusSingle), for: .depth)
        #expect(model.parameterPanelContent(.depth).chips.map(\.isSelected) == [true, false, false])
        model.stepParameter(.depth, by: -10)
        let content = model.parameterPanelContent(.depth)
        #expect(content.valueText == "∞" && content.chips[2].isSelected, "mover la escala pasa a MF")
        #expect(content.minimumText == "∞")
    }

    @Test func tintChipsFollowTheSideOfTheValue() {
        let (model, _) = makeInteractionModel()
        #expect(model.parameterPanelContent(.tint).chips.map(\.isSelected) == [true, false, false], "neutro")
        model.selectParameterChip(.tintSide(1), for: .tint)
        #expect(model.parameterPanelContent(.tint).valueText == "+20")
        model.stepParameter(.tint, by: 3)
        #expect(model.parameterPanelContent(.tint).chips.map(\.isSelected) == [false, false, true], "sigue en magenta")
        let cue = model.hapticCue
        model.selectParameterChip(.tintSide(1), for: .tint)
        #expect(model.hapticCue == cue, "ya está en magenta: no cambia")
        model.selectParameterChip(.tintSide(-1), for: .tint)
        #expect(model.parameterPanelContent(.tint).valueText == "−20")
    }

    @Test func exposureCompensationReferencesAndText() {
        let (model, _) = makeInteractionModel()
        let content = model.parameterPanelContent(.exposureCompensation)
        #expect(content.chips.map(\.text) == ["−1 EV", "−0.3 EV", "0 EV", "+1 EV"].map(localizedDecimal))
        #expect(content.chips[2].isSelected)
        model.selectParameterChip(content.chips[1].action, for: .exposureCompensation)
        #expect(model.parameterPanelContent(.exposureCompensation).valueText == localizedDecimal("−0.3 EV"))
        #expect(content.minimumText == localizedDecimal("−3.0 EV") && content.maximumText == localizedDecimal("+3.0 EV"))
    }

    @Test func apertureReferencesAreFNumbers() {
        let (model, _) = makeInteractionModel()
        let chips = model.parameterPanelContent(.aperture).chips
        #expect(chips.map(\.text) == ["Auto", "f/1.8", "f/2.8", "f/4"].enumerated().map { $0.offset == 0 ? chips[0].text : localizedDecimal($0.element) })
        model.selectParameterChip(chips[2].action, for: .aperture)
        #expect(model.parameterPanelContent(.aperture).valueText == localizedDecimal("f/2.8"))
    }

    // MARK: - Obturación

    @Test func shutterKeepsAutoBulbAndTheLongestExposure() {
        let (model, _) = makeInteractionModel()
        #expect(model.shutterSettings.mode == .automatic)
        model.stepParameter(.shutter, by: 2)
        #expect(model.parameterPanelContent(.shutter).valueText == "1/30")
        model.setParameterIndex(1000, for: .shutter)
        #expect(model.parameterPanelContent(.shutter).valueText == "30″")
        model.selectParameterChip(.shutterMode(.bulb), for: .shutter)
        #expect(model.shutterSettings.mode == .bulb)
        model.selectParameterChip(.shutterMode(.bulb), for: .shutter)
        #expect(model.shutterSettings.mode == .manual, "volver a pulsar regresa al tiempo manual")
    }

    @Test func videoOffersTheShutterAngleAndHasNoBulb() {
        let (model, _) = makeInteractionModel()
        model.selectParameterChip(.shutterMode(.bulb), for: .shutter)
        model.setCaptureMode(.video)
        #expect(model.shutterSettings.mode == .automatic, "Bulb no existe en vídeo")
        let chips = model.parameterPanelContent(.shutter).chips
        #expect(!chips.contains { $0.action == .shutterMode(.bulb) })
        model.selectParameterChip(.shutterScale(.angle), for: .shutter)
        var content = model.parameterPanelContent(.shutter)
        #expect(content.scaleCount == ShutterAngles.all.count && content.valueText == ShutterAngles.text(180))
        model.stepParameter(.shutter, by: -1)
        #expect(model.shutterSettings.angle == 172.8)
        #expect(model.shutterSettings.speedIndex == ShutterSpeeds.defaultIndex, "el tiempo no cambia al mover el ángulo")
        model.setCaptureMode(.photo)
        content = model.parameterPanelContent(.shutter)
        #expect(content.scaleCount == ShutterSpeeds.all.count, "en foto la escala vuelve a ser de tiempos")
    }

    @Test func speedsReadAsPhotographersWriteThem() {
        #expect(ShutterSpeeds.all.map(ShutterSpeeds.text).prefix(10) == ["1/8000", "1/4000", "1/2000", "1/1000", "1/500", "1/250",
                                                                          "1/125", "1/60", "1/30", "1/15"])
        #expect(ShutterSpeeds.text(15) == "15″")
    }

    /// Los decimales siguen el idioma del dispositivo: «0,3» en español, «0.3» en inglés.
    private func localizedDecimal(_ text: String) -> String {
        let separator = Locale.current.decimalSeparator ?? "."
        return text.replacingOccurrences(of: ".", with: separator)
    }
}
