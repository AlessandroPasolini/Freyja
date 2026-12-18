import CoreGraphics
import Testing
@testable import Freyja

/// Catálogo de controles: cada uno es accesible y tiene su receta de cristal.
@Suite("Catálogo de controles", .tags(.designTokens))
struct ControlCatalogTests {
    @Test(arguments: CameraControl.allCases)
    func controlsMeetTheMinimumHitSize(control: CameraControl) {
        #expect(control.hitFrame.width >= CameraControl.minimumHitSize)
        #expect(control.hitFrame.height >= CameraControl.minimumHitSize)
    }

    @Test func everyGlassRecipeHasAnOwnerControl() {
        for recipe in CameraStyleSheet.glassControls {
            #expect(CameraControl.allCases.contains { $0.glassControl == recipe.name }, "\(recipe.name)")
        }
    }
}
