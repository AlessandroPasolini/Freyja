import CoreGraphics
import Testing
@testable import Freyja

/// El diseño v2 se pasa al lienzo de la pantalla principal: sus piezas deben caer donde caen las del v1.
@Suite("Tokens del diseño v2", .tags(.designTokens))
struct DesignV2TokenTests {
    private let canvas = CGRect(origin: .zero, size: CameraStyleSheet.canvasSize)

    @Test func screensShareTheCanvasOfTheMainScreen() {
        // El obturador del v2 (anillo de grabar) está centrado donde el del v1
        let shutter = CameraShapes[.shutterRim].bounds
        let ring = DesignV2StyleSheet.Recording.stopRing.frame
        #expect(abs(ring.midX - shutter.midX) < 1 && abs(ring.midY - shutter.midY) < 1)
        // El tiempo va dentro de la píldora
        let pill = CameraControl.captureMode.visualFrame
        #expect(pill.insetBy(dx: -2, dy: -2).contains(DesignV2StyleSheet.Recording.timerBackground.frame))
    }

    @Test func menuHasNineOptionsInThreeRows() {
        let circles = DesignV2StyleSheet.Menu.optionCircles
        #expect(circles.count == 9)
        let rows = Dictionary(grouping: circles) { ($0.minY / 10).rounded() }
        #expect(rows.count == 3 && rows.values.allSatisfy { $0.count == 3 })
        #expect(circles.allSatisfy { DesignV2StyleSheet.Menu.panel.frame.contains($0) })
    }

    @Test func configWheelIsSymmetricAroundTheCenterMark() {
        let ticks = DesignV2StyleSheet.Config.wheelTicks
        let center = DesignV2StyleSheet.Config.wheelCenter.frame.midX
        #expect(abs(center - canvas.midX) < 0.5)
        let left = ticks.centersX.filter { $0 < center }, right = ticks.centersX.filter { $0 > center }
        #expect(left.count == right.count)
        #expect(ticks.spacing > 10 && ticks.spacing < 30)
    }

    @Test func contextualPanelsStayInsideTheCanvas() {
        let panels = [DesignV2StyleSheet.Contextual.main1, DesignV2StyleSheet.Contextual.main2, DesignV2StyleSheet.Contextual.special1, DesignV2StyleSheet.Contextual.special2].map(\.frame)
        #expect(panels.allSatisfy { canvas.insetBy(dx: -1, dy: -1).contains($0) })
    }
}
