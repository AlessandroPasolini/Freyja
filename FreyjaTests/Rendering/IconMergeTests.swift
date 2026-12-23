import CoreImage
import Metal
import Testing
@testable import Freyja

/// La fusión de iconos (`mergesNormalLayers`) da el mismo fotograma que componerlos uno a uno, salvo el redondeo del
/// horneado, con iconos encendidos, girados o pulsados.
@MainActor
@Suite("Fusión de capas normales")
struct IconMergeTests {
    private let space = DesignSpace(pixelsPerPoint: 2, canvasSize: CameraStyleSheet.canvasSize)
    /// Igual que en el banco: el redondeo de hornear la pila en medio flotante.
    private let tolerance255 = 0.05

    private func states() -> [(String, CameraSceneState)] {
        let (model, clock) = makeInteractionModel()
        var result: [(String, CameraSceneState)] = [("reposo", model.sceneState(at: clock.now))]
        model.topBarButtonReleased(.flash)
        model.topBarButtonReleased(.livePhoto)
        clock.now += 1
        result.append(("encendidos", model.sceneState(at: clock.now)))
        var rotated = model.sceneState(at: clock.now)
        rotated.iconRotationDegrees = 90
        result.append(("girados", rotated))
        return result
    }

    @Test func mergedIconsGiveTheSameFrame() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let background = CIImage(color: CIColor(red: 0.3, green: 0.5, blue: 0.7)).cropped(to: space.pixelExtent)
        var merging = RenderOptimizations()
        merging.mergesNormalLayers = true
        let reference = CameraCompositeRenderer(device: device)
        let merged = CameraCompositeRenderer(device: device, optimizations: merging)
        for (name, state) in states() {
            let expected = SRGBBitmap(image: reference.compose(backgroundPlacedOnCanvas: background, space: space, state: state),
                                      extent: space.pixelExtent, context: reference.context)
            let actual = SRGBBitmap(image: merged.compose(backgroundPlacedOnCanvas: background, space: space, state: state),
                                    extent: space.pixelExtent, context: merged.context)
            let whole = CGRect(origin: .zero, size: CGSize(width: actual.width, height: actual.height))
            let rms = actual.rootMeanSquareError255(against: expected, in: whole)
            #expect(rms <= tolerance255, "\(name): \(rms)/255")
        }
    }

    @Test func rowsKeepOrderAndSeparateWhatDoesNotOverlap() {
        let square = { (y: CGFloat) in CIImage(color: .white).cropped(to: CGRect(x: 0, y: y, width: 10, height: 10)) }
        let rows = CameraCompositeRenderer.rows(of: [square(0), square(100), square(5), square(200)])
        #expect(rows.count == 3)
        #expect(rows.first { $0.count == 2 }?.map(\.extent.minY) == [0, 5])
    }
}
