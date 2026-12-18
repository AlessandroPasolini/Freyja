import CoreGraphics
import Testing
@testable import Freyja

/// Formas generadas desde los .pxd y sus sustitutos nativos (SF Symbols y fuente del sistema).
@Suite("Catálogo de formas", .tags(.designTokens))
struct ShapeCatalogTests {
    @Test(arguments: ShapeTag.allCases)
    func everyShapeHasAPathInsideTheCanvas(tag: ShapeTag) {
        let token = CameraShapes[tag]
        let canvas = CGRect(origin: .zero, size: CameraStyleSheet.canvasSize)
        #expect(!token.path.isEmpty)
        #expect(canvas.insetBy(dx: -1, dy: -1).contains(token.bounds) || tag == .frostedBarTop || tag == .frostedBarTopClip)
    }

    @Test func nativeGlyphsReplaceEveryIconAndOptionGlyph() {
        for recipe in CameraStyleSheet.icons {
            #expect(CameraShapes[recipe.shape].nativeGlyph != nil, "\(recipe.shape)")
        }
        for option in SettingsSheetStyleSheet.options {
            #expect(CameraShapes[option.glyph.shape].nativeGlyph != nil)
            #expect(CameraShapes[option.label.shape].nativeGlyph != nil)
        }
    }
}
