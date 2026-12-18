import CoreGraphics
import Testing
@testable import Freyja

/// Disposición de la hoja de ajustes generada desde CámaraMenú.pxd.
@Suite("Disposición de la hoja de ajustes", .tags(.designTokens))
struct SettingsSheetLayoutTests {
    @Test func settingsOptionsAreAThreeByThreeGrid() {
        let centers = SettingsSheetStyleSheet.options.map { CameraShapes[$0.circle.shape].bounds }.map { CGPoint(x: $0.midX, y: $0.midY) }
        #expect(centers.count == 9)
        for row in 0..<3 {
            let rowCenters = centers[(row * 3)..<(row * 3 + 3)]
            #expect(rowCenters.allSatisfy { abs($0.y - rowCenters.first!.y) < 1 }, "fila \(row + 1)")
            #expect(zip(rowCenters, rowCenters.dropFirst()).allSatisfy { $0.x < $1.x }, "fila \(row + 1) en orden de lectura")
        }
    }
}
