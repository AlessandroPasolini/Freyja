import CoreGraphics
import Foundation
import Testing
@testable import Freyja

/// Recorrido 6: apertura, arrastre, umbral de cierre e interruptores de la hoja de ajustes.
@MainActor
@Suite("Hoja de ajustes", .tags(.interaction))
struct SettingsSheetInteractionTests {
    @Test func settingsSheetStartsHiddenAndGrowsFromThePill() {
        let (model, clock) = makeInteractionModel()
        #expect(!model.sceneState(at: clock.now).settingsSheet.isVisible)
        model.toggleSettingsSheet()
        let halfway = model.sceneState(at: clock.now + CameraMotionTokens.sheetAppear.duration / 2).settingsSheet
        #expect(halfway.growth > 0.5 && halfway.growth < 1, "crece desacelerando")
        #expect(halfway.presentation == 1, "no se desliza: crece en su sitio desde la píldora")
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.sheetAppear.duration).settingsSheet.growth == 1)
        clock.now += 1
        model.toggleSettingsSheet()
        #expect(!model.sceneState(at: clock.now + CameraMotionTokens.sheetDisappear.duration).settingsSheet.isVisible,
                "vuelve a la píldora")
    }

    @Test func shortDragSettlesBackAndLongDragCloses() {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        clock.now += 1
        let travel = CameraMotionTokens.sheetTravel
        model.sheetDragChanged(translationY: travel * 0.1)
        #expect(abs(model.sceneState(at: clock.now).settingsSheet.presentation - 0.9) < 1e-9, "sigue al dedo")
        model.sheetDragEnded(predictedTranslationY: travel * 0.15)
        #expect(model.isSettingsSheetShown)
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.sheetSettle.duration).settingsSheet.presentation == 1)

        clock.now += 1
        model.sheetDragChanged(translationY: travel * 0.2)
        model.sheetDragEnded(predictedTranslationY: travel * 0.6)
        #expect(!model.isSettingsSheetShown)
        #expect(!model.sceneState(at: clock.now + CameraMotionTokens.sheetDisappear.duration).settingsSheet.isVisible)
    }

    /// Hacia arriba no sube la hoja: recorre las filas de opciones (decisión del autor del 18/12/2026) y, pasada la
    /// última, solo estira un poco.
    @Test func draggingUpScrollsTheOptionsAndOnlyStretchesALittlePastTheLastRow() {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        clock.now += 1
        let maximum = SettingsSheetLayout.maximumScroll(optionCount: SettingsSheetOption.allCases.count)
        let extra = CameraMotionTokens.sheetTravel
        model.sheetDragChanged(translationY: -(maximum + extra))
        let sheet = model.sceneState(at: clock.now).settingsSheet
        #expect(sheet.presentation == 1)
        #expect(abs(sheet.scrollOffset - Double(maximum + extra * CGFloat(CameraMotionTokens.sheetRubberBand))) < 1e-6)
    }

    @Test func crossingTheDismissThresholdTicksOnceEachWay() {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        clock.now += 1
        let travel = CameraMotionTokens.sheetTravel
        model.sheetDragChanged(translationY: travel * 0.1)
        let before = model.hapticCue
        model.sheetDragChanged(translationY: travel * 0.4)
        model.sheetDragChanged(translationY: travel * 0.45)
        #expect(model.hapticCue != before && model.hapticCue?.token == CameraMotionTokens.sheetThresholdHaptic)
        let armed = model.hapticCue
        model.sheetDragChanged(translationY: travel * 0.1)
        #expect(model.hapticCue != armed, "volver por debajo del umbral también avisa")
    }

    @Test func theOptionsFollowTheGridInReadingOrderAndZebraComesAfterTheNine() {
        #expect(SettingsSheetStyleSheet.options.count == SettingsSheetLayout.documentOptionCount)
        #expect(SettingsSheetOption.allCases == [.shutter, .whiteBalance, .iso, .depth, .tint, .exposureCompensation,
                                                 .aperture, .macro, .level, .zebra])
        #expect(SettingsSheetOption.iso.glyph(isOn: false) == .text("ISO"))
        #expect(SettingsSheetOption.allCases.filter(\.isToggle) == [.macro, .level, .zebra])
        // Zebra, la décima, va en la primera columna de la cuarta fila: la receta de la primera, una fila por debajo de la tercera
        let zebra = SettingsSheetOption.zebra.rawValue
        #expect(SettingsSheetLayout.recipeIndex(of: zebra) == 0)
        #expect(SettingsSheetLayout.frame(of: zebra, scroll: 0).minY > SettingsSheetLayout.viewport.maxY, "en reposo no se ve")
        #expect(SettingsSheetLayout.frame(of: 6, scroll: 0).maxY < SettingsSheetLayout.viewport.maxY, "la tercera fila sí")
    }

    @Test func draggingUpScrollsToTheNextRowAndZebraToggles() {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        let pitch = SettingsSheetLayout.rowPitch
        model.sheetDragChanged(translationY: -pitch * 0.7)
        #expect(model.sceneState(at: clock.now).settingsSheet.presentation == 1, "hacia arriba no mueve la hoja")
        model.sheetDragEnded(predictedTranslationY: -pitch * 0.7)
        #expect(model.settingsScrollOffset == pitch, "se asienta en la fila siguiente")
        let scrolled = model.sceneState(at: clock.now + 1).settingsSheet.scrollOffset
        #expect(abs(scrolled - Double(pitch)) < 0.001)
        let zebra = SettingsSheetOption.zebra.rawValue
        #expect(SettingsSheetLayout.viewport.contains(CGPoint(x: SettingsSheetLayout.frame(of: zebra, scroll: pitch).midX,
                                                              y: SettingsSheetLayout.frame(of: zebra, scroll: pitch).midY)))
        model.toggleOption(zebra)
        #expect(model.isOptionOn(.zebra) && model.shownParameterPanel == nil, "es un interruptor")
        // Ya desplazada, hacia abajo vuelve a las primeras filas en lugar de cerrar la hoja
        model.sheetDragChanged(translationY: pitch)
        model.sheetDragEnded(predictedTranslationY: pitch)
        #expect(model.settingsScrollOffset == 0 && model.isSettingsSheetShown)
        #expect(!model.scrollSettingsSheet(rows: -1), "no hay nada por encima")
        #expect(model.scrollSettingsSheet(rows: 1))
    }

    /// Con las opciones desplazadas, un arrastre continuo hacia abajo sin soltar primero las devuelve a las primeras filas
    /// y luego, en el mismo gesto, baja la hoja: lo que se ve bajo el dedo avanza siempre hacia abajo, sin saltos.
    @Test func aContinuousDragDownScrollsBackThenLowersTheSheetWithoutJumps() {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        clock.now += 1
        let pitch = SettingsSheetLayout.rowPitch
        model.sheetDragChanged(translationY: -pitch)
        model.sheetDragEnded(predictedTranslationY: -pitch)
        clock.now += 1
        #expect(model.settingsScrollOffset == pitch)

        let travel = CameraMotionTokens.sheetTravel
        var previous = -Double.infinity
        var largestStep = 0.0
        let step: CGFloat = 1.5
        for index in 1...Int((pitch + travel * 0.4) / step) {
            let translation = CGFloat(index) * step
            model.sheetDragChanged(translationY: translation)
            let sheet = model.sceneState(at: clock.now).settingsSheet
            // Posición en pantalla del contenido: baja al desplazar hacia arriba las filas y al bajar la hoja
            let position = -sheet.scrollOffset + (1 - sheet.presentation) * Double(travel)
            #expect(position >= previous - 1e-9, "retrocede con \(translation): \(position) < \(previous)")
            if previous.isFinite { largestStep = max(largestStep, position - previous) }
            previous = position
        }
        #expect(largestStep <= Double(step) + 1e-6, "sin saltos: el contenido nunca avanza más que el dedo")
        let sheet = model.sceneState(at: clock.now).settingsSheet
        #expect(sheet.scrollOffset == 0)
        #expect(abs(sheet.presentation - (1 - 0.4)) < 0.02, "la hoja baja desde donde el dedo dejó las filas")
        model.sheetDragEnded(predictedTranslationY: pitch + travel * 0.4)
        #expect(!model.isSettingsSheetShown, "pasado el umbral, se cierra")
    }

    /// Un gesto que el sistema cancela sin terminar no deja su punto de partida al siguiente.
    @Test func aCancelledDragDoesNotLeakIntoTheNextOne() {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        clock.now += 1
        let pitch = SettingsSheetLayout.rowPitch
        model.sheetDragChanged(translationY: -pitch)
        model.sheetDragCancelled()
        #expect(model.settingsScrollOffset == pitch, "se asienta donde estaba el dedo")
        clock.now += 1
        model.sheetDragChanged(translationY: pitch * 0.2)
        #expect(abs(model.settingsScrollOffset - pitch * 0.8) < 1e-6, "el siguiente gesto parte de la fila asentada")
        model.sheetDragEnded(predictedTranslationY: pitch * 0.2)
        model.sheetDragCancelled()
        #expect(model.settingsScrollOffset == pitch, "tras terminar, cancelar no hace nada")
    }

    /// El indicador de desplazamiento solo se ve mientras las opciones se desplazan (decisión del autor, 19/12/2026).
    @Test func theScrollIndicatorShowsOnlyWhileScrolling() {
        let (model, _) = makeInteractionModel()
        model.showSettingsSheet()
        #expect(!model.isSettingsScrollIndicatorShown, "en reposo no se ve")
        let pitch = SettingsSheetLayout.rowPitch
        model.sheetDragChanged(translationY: -pitch / 2)
        #expect(model.isSettingsScrollIndicatorShown, "aparece al desplazar")
        model.hideSettingsScrollIndicator()
        #expect(model.isSettingsScrollIndicatorShown, "con el dedo encima se queda")
        model.sheetDragEnded(predictedTranslationY: -pitch)
        #expect(model.isSettingsScrollIndicatorShown, "sigue mientras se asienta")
        model.hideSettingsScrollIndicator()
        #expect(!model.isSettingsScrollIndicatorShown, "desaparece tras la pausa en reposo")
        model.scrollSettingsSheet(rows: -1)
        #expect(model.isSettingsScrollIndicatorShown, "VoiceOver también lo muestra al pasar de fila")
        model.hideSettingsSheet()
        #expect(!model.isSettingsScrollIndicatorShown, "se va con la hoja")
    }

    @Test func theScrollIndicatorFollowsTheScrollAndDoesNotExistWithNineOptionsOrFewer() {
        #expect(SettingsSheetLayout.scrollIndicator(optionCount: SettingsSheetLayout.documentOptionCount, scroll: 0) == nil)
        #expect(SettingsSheetLayout.scrollIndicator(optionCount: 4, scroll: 0) == nil)
        let count = SettingsSheetOption.allCases.count
        let maximum = SettingsSheetLayout.maximumScroll(optionCount: count)
        guard let top = SettingsSheetLayout.scrollIndicator(optionCount: count, scroll: 0),
              let bottom = SettingsSheetLayout.scrollIndicator(optionCount: count, scroll: maximum) else {
            Issue.record("con diez opciones hay indicador")
            return
        }
        let viewport = SettingsSheetLayout.viewport
        #expect(top.minY > viewport.minY && bottom.maxY < viewport.maxY, "dentro de la ventana de opciones")
        #expect(abs(top.height - bottom.height) < 1e-9 && top.height < viewport.height)
        #expect(bottom.minY > top.minY, "baja con el desplazamiento")
        #expect(top.maxX < CameraShapes[SettingsSheetStyleSheet.panel.shape].bounds.maxX, "dentro de la hoja")
    }

    @Test func togglesTurnYellowWhenOnAndWhiteWhenOff() {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        let macro = SettingsSheetOption.macro.rawValue
        #expect(!model.isOptionOn(.macro), "empieza apagada")
        #expect(model.sceneState(at: clock.now).settingsSheet.optionContents[macro]?.glyph == .symbol(["camera.macro.slash"]))
        model.toggleOption(macro)
        #expect(model.isOptionOn(.macro))
        #expect(model.hapticCue?.token == CameraMotionTokens.optionOnHaptic)
        let on = model.sceneState(at: clock.now + CameraMotionTokens.optionHighlight.duration).settingsSheet
        #expect(on.optionContents[macro]?.highlight == 1, "encendida, en amarillo")
        #expect(on.optionContents[macro]?.glyph == .symbol(["camera.macro"]))
        #expect(on.onAmount(ofOption: macro) == 1, "no se atenúa: el estado lo dice el color")
        #expect(on.optionContents[SettingsSheetOption.level.rawValue]?.highlight == 0, "las demás siguen en blanco")
        clock.now += 1
        model.toggleOption(macro)
        #expect(model.hapticCue?.token == CameraMotionTokens.optionOffHaptic)
        #expect(model.sceneState(at: clock.now + CameraMotionTokens.optionHighlight.duration).settingsSheet.optionContents[macro]?.highlight == 0)
    }

    @Test func reduceMotionFadesTheSheetInPlace() {
        let (model, clock) = makeInteractionModel(reduceMotion: true)
        model.showSettingsSheet()
        let state = model.sceneState(at: clock.now + CameraMotionTokens.sheetCrossfade.duration / 2).settingsSheet
        #expect(state.presentation == 1 && state.growth == 1, "ni se desliza ni crece")
        #expect(state.opacity > 0 && state.opacity < 1)
    }
}
