import CoreImage
import Metal
import Testing
@testable import Freyja

/// Con cola de horneado el render no espera: mientras falta algo sale sin ello y, cuando todo está horneado, el fotograma
/// es idéntico al del render que hornea en el momento.
@MainActor
@Suite("Horneado en segundo plano")
struct BackgroundBakeTests {
    private let space = DesignSpace(pixelsPerPoint: 2, canvasSize: CameraStyleSheet.canvasSize)

    private func bitmap(_ image: CIImage, context: CIContext) -> [UInt8] {
        SRGBBitmap(image: image, extent: space.pixelExtent, context: context).bytes
    }

    @Test func finishedBakesGiveTheSameFrameAsImmediateBakes() async throws {
        let (model, clock) = makeInteractionModel()
        model.showSettingsSheet()
        model.toggleOption(SettingsSheetOption.macro.rawValue)
        let state = model.sceneState(at: clock.now + 1)
        let device = try #require(MTLCreateSystemDefaultDevice())
        let background = CIImage(color: CIColor(red: 0.3, green: 0.5, blue: 0.7)).cropped(to: space.pixelExtent)

        let immediate = CameraCompositeRenderer(device: device)
        let expected = bitmap(immediate.compose(backgroundPlacedOnCanvas: background, space: space, state: state), context: immediate.context)

        let live = CameraCompositeRenderer(device: device)
        let queue = DispatchQueue(label: "prueba.horneado")
        live.bakeQueue = queue
        // Sin escena todavía: solo el fondo
        let first = live.compose(backgroundPlacedOnCanvas: background, space: space, state: state)
        #expect(bitmap(first, context: live.context) == bitmap(background, context: live.context))
        // Cada vuelta deja que la cola termine lo encargado hasta entonces (escena, luego los símbolos y textos)
        for _ in 0..<4 {
            await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
            _ = live.compose(backgroundPlacedOnCanvas: background, space: space, state: state)
        }
        let settled = live.compose(backgroundPlacedOnCanvas: background, space: space, state: state)
        #expect(bitmap(settled, context: live.context) == expected)
    }
}
