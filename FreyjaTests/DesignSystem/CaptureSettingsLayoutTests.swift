import CoreGraphics
import Testing
@testable import Freyja

/// Colocación del popover «Ajustes de captura» (Ajustes.pxd) sobre el botón izquierdo de la barra inferior.
@Suite("Disposición de los ajustes de captura", .tags(.designTokens))
struct CaptureSettingsLayoutTests {
    private let anchor = CameraControl.cameraModes.visualFrame
    private let canvas = CameraStyleSheet.canvasSize
    private var layout: CaptureSettingsLayout {
        CaptureSettingsLayout(anchor: anchor, canvasWidth: canvas.width, margin: CameraMotionTokens.captureSettingsMargin,
                              anchorGap: CameraMotionTokens.captureSettingsAnchorGap)
    }

    @Test func popoverIsLargeAndInsideTheCanvas() {
        let frame = layout.frame
        let margin = CameraMotionTokens.captureSettingsMargin
        #expect(abs(frame.minX - margin) < 0.001 && abs(canvas.width - frame.maxX - margin) < 0.001, "casi todo el ancho")
        #expect(frame.minY > CameraShapes[.frostedBarTop].bounds.maxY, "no tapa la barra superior")
        #expect(frame.maxY < anchor.minY, "queda por encima del botón")
    }

    @Test func tailPointsAtTheButtonWithoutTouchingTheCorner() {
        let layout = layout
        #expect(abs(layout.tailTip.x - anchor.midX) < 0.001)
        #expect(abs(anchor.minY - layout.tailTip.y - CameraMotionTokens.captureSettingsAnchorGap) < 0.001)
        let balloon = CaptureSettingsStyleSheet.balloon
        let baseLeft = layout.tailTip.x - balloon.tailBaseWidth / 2 * layout.documentScale * layout.tailScale
        let cornerEnd = layout.balloonOrigin.x + balloon.cornerRadius * layout.documentScale
        #expect(layout.tailScale > 0 && layout.tailScale <= 1)
        #expect(baseLeft >= cornerEnd - 0.001, "la cola empieza donde acaba la esquina redondeada")
    }

    @Test func compressionMarksMatchTheThumbTravel() {
        let slider = CaptureSettingsStyleSheet.compression
        let first = slider.track.minX + slider.tickFractions.first! * slider.track.width
        let last = slider.track.minX + slider.tickFractions.last! * slider.track.width
        // En el documento, la primera y la última marca quedan bajo el centro del mando en los extremos de su recorrido
        #expect(abs(slider.thumbCenterX(for: 0) - first) < 0.5)
        #expect(abs(slider.thumbCenterX(for: 1) - last) < 0.5)
        #expect(abs(slider.value(atDocumentX: slider.thumbCenterX(for: 0.37)) - 0.37) < 1e-9)
        #expect(slider.ticksReached(by: 0) == 0)
        #expect(slider.ticksReached(by: 1) == slider.tickFractions.count - 1)
    }
}
