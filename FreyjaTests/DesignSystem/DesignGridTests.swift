import CoreGraphics
import Testing
@testable import Freyja

/// Rejilla de diseño de 3 × 3 celdas de 7 × 7 módulos y la colocación del panel de obturación sobre ella.
@Suite("Rejilla de diseño", .tags(.designTokens))
struct DesignGridTests {
    @Test func threeCellsOfSevenModulesPerSide() {
        let grid = DesignGrid(frame: CGRect(x: 0, y: 100, width: 210, height: 420))
        #expect(DesignGrid.modulesPerSide == 21)
        #expect(grid.moduleWidth == 10 && grid.moduleHeight == 20)
        #expect(grid.cell(column: 1, row: 2) == CGRect(x: 70, y: 380, width: 70, height: 140))
        #expect(grid.point(column: 21, row: 21) == CGPoint(x: 210, y: 520))
    }

    @Test func parameterPanelsFillTheBottomBarAndAreSymmetric() {
        let layout = ParameterPanelLayout()
        let frame = layout.frame
        #expect(frame == CameraShapes[.frostedBarBottom].bounds)
        let elements = [layout.backButton, layout.title, layout.resetButton, layout.value, layout.minusButton, layout.scale,
                        layout.plusButton, layout.minimumLabel, layout.maximumLabel, layout.lockButton, layout.chips]
        #expect(elements.allSatisfy { frame.contains($0) }, "todo cabe en el panel")
        for centered in [layout.title, layout.value, layout.scale, layout.chips] {
            #expect(abs(centered.midX - frame.midX) < 0.001)
        }
        // Los botones redondos son simétricos dos a dos y el candado queda bajo volver
        #expect(abs(layout.backButton.midX + layout.resetButton.midX - 2 * frame.midX) < 0.001)
        #expect(abs(layout.minusButton.midX + layout.plusButton.midX - 2 * frame.midX) < 0.001)
        #expect(layout.lockButton.minX == layout.backButton.minX)
        #expect(layout.minimumLabel.minX == layout.scale.minX && layout.maximumLabel.maxX == layout.scale.maxX)
        #expect(layout.value.maxY <= layout.scale.minY && layout.maximumLabel.maxY <= layout.chips.minY)
    }
}
