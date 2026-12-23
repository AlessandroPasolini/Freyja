import CoreImage
import Foundation
import Metal
import Testing
@testable import Freyja

/// Estrés del render en vivo: un hilo propio compone sin parar estados que cambian los iconos, la hoja y la escala del
/// zoom mientras la cola de horneado escribe en las cachés de la escena. Pensada para ejecutarse con Thread Sanitizer y
/// Address Sanitizer (`-enableThreadSanitizer YES`, `-enableAddressSanitizer YES`): sin ellos solo comprueba que no se cae.
@MainActor
@Suite("Estrés del render con horneado en segundo plano", .serialized)
struct RenderStressTests {
    private static let frames = 240

    /// Estados que obligan a hornear cosas nuevas casi en cada fotograma: flash, Live, filtros, opciones de la hoja y zoom.
    private func changingStates() -> [CameraSceneState] {
        let (model, clock) = makeInteractionModel()
        var states: [CameraSceneState] = []
        for frame in 0..<Self.frames {
            switch frame % 8 {
            case 0: model.topBarButtonReleased(.flash)
            case 1: model.topBarButtonReleased(.livePhoto)
            case 2: model.topBarButtonReleased(.grid)
            case 3: model.isSettingsSheetShown ? model.hideSettingsSheet() : model.showSettingsSheet()
            case 4 where model.isSettingsSheetShown: model.toggleOption(SettingsSheetOption.macro.rawValue)
            default: break
            }
            clock.now += 1.0 / 60
            var state = model.sceneState(at: clock.now)
            // Cada fotograma una lectura de zoom distinta: un texto nuevo que hornear
            state.zoomDial = ZoomDialState(zoom: 0.5 + Double(frame) * 0.037, layout: .fallback)
            states.append(state)
        }
        return states
    }

    @Test func composingOnARenderThreadWhileTheBakeQueueWrites() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let states = changingStates()
        let space = DesignSpace(pixelsPerPoint: 1179.0 / 720, canvasSize: CameraStyleSheet.canvasSize)
        let background = CIImage(color: CIColor(red: 0.3, green: 0.5, blue: 0.7)).cropped(to: space.pixelExtent)
        let renderer = CameraCompositeRenderer(device: device)
        renderer.bakeQueue = DispatchQueue(label: "prueba.estrés.horneado", qos: .userInitiated)
        nonisolated(unsafe) let unsafeRenderer = renderer
        let composed = await withCheckedContinuation { (continuation: CheckedContinuation<Int, Never>) in
            // Como el hilo de render de la app: un solo hilo usa el renderer, la cola hornea a la vez
            let thread = Thread {
                var count = 0
                for state in states {
                    let image = unsafeRenderer.compose(backgroundPlacedOnCanvas: background, space: space, state: state)
                    if !image.extent.isEmpty { count += 1 }
                }
                continuation.resume(returning: count)
            }
            thread.name = "prueba.estrés.render"
            thread.start()
        }
        #expect(composed == states.count)
    }

    /// Varios hilos piden a la vez los mismos símbolos y textos a una escena mientras la cola los hornea.
    @Test func sceneCachesFromSeveralThreadsAtOnce() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let space = DesignSpace(pixelsPerPoint: 1179.0 / 720, canvasSize: CameraStyleSheet.canvasSize)
        let context = CIContext(mtlDevice: device)
        let scene = PreparedScene(space: space, context: context)
        let queue = DispatchQueue(label: "prueba.estrés.escena")
        let icon = try #require(scene.icons.first)
        let symbols = ["bolt.fill", "bolt.slash.fill", "bolt.badge.automatic.fill", "livephoto", "livephoto.slash", "grid"]
        await withTaskGroup(of: Void.self) { group in
            for worker in 0..<4 {
                group.addTask {
                    for round in 0..<60 {
                        let symbol = symbols[(round + worker) % symbols.count]
                        let mode: BakeMode = round % 3 == 0 ? .immediately : .inBackground(queue)
                        _ = scene.appIcon(icon, symbol: symbol, color: round % 2 == 0 ? nil : CameraMotionTokens.activeIconColor,
                                          mode: mode)
                        _ = scene.zoomDialText("\(round % 20)×", capHeight: ZoomDialMetrics.factorCapHeight,
                                               highlighted: worker % 2 == 0, mode: mode)
                    }
                }
            }
        }
        await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
        #expect(scene.appIcon(icon, symbol: symbols[0], color: nil, mode: .inBackground(queue)) != nil)
    }
}
