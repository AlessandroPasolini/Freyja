import CoreImage
import MetalKit
import QuartzCore
import SwiftUI

/// Dibuja el lienzo de diseño (720 × 1560 pt) escalado al ancho de la vista, a resolución nativa y a 60 fps.
struct MetalCompositeView: UIViewRepresentable {
    /// `nil` o sin fotogramas todavía (simulador, sin permiso de cámara): el fondo es negro.
    let source: BackgroundSource?
    var galleryPhotoSource: GalleryPhotoSource?
    let stateProvider: CameraSceneStateProvider

    func makeCoordinator() -> Coordinator {
        Coordinator(source: source, galleryPhotoSource: galleryPhotoSource, stateProvider: stateProvider)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.framebufferOnly = false
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 60
        view.isOpaque = true
        view.isUserInteractionEnabled = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.source = source
        context.coordinator.galleryPhotoSource = galleryPhotoSource
        context.coordinator.stateProvider = stateProvider
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let device: MTLDevice
        var source: BackgroundSource?
        var galleryPhotoSource: GalleryPhotoSource?
        var stateProvider: CameraSceneStateProvider
        private let commandQueue: MTLCommandQueue
        private let renderer: CameraCompositeRenderer
        private let outputColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        private lazy var histogramSampler = HistogramSampler(context: renderer.context)

        init(source: BackgroundSource?, galleryPhotoSource: GalleryPhotoSource?, stateProvider: CameraSceneStateProvider) {
            guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
                preconditionFailure("Metal no disponible")
            }
            self.device = device
            commandQueue = queue
            self.source = source
            self.galleryPhotoSource = galleryPhotoSource
            self.stateProvider = stateProvider
            renderer = CameraCompositeRenderer(device: device)
            // El fotograma no espera a ningún horneado: la escena y los símbolos de la app se preparan aparte
            renderer.bakeQueue = DispatchQueue(label: "Freyja.horneado", qos: .userInitiated)
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let drawableSize = view.drawableSize
            guard drawableSize.width > 0, drawableSize.height > 0,
                  let drawable = RenderSignposts.interval("Drawable", { view.currentDrawable }),
                  let commandBuffer = commandQueue.makeCommandBuffer() else { return }
            commandBuffer.label = "Freyja fotograma"

            let canvasSize = CameraStyleSheet.canvasSize
            let space = DesignSpace(pixelsPerPoint: drawableSize.width / canvasSize.width, canvasSize: canvasSize)
            // Sin fotograma se compone igual sobre negro: la interfaz se ve desde el primer momento
            let state = RenderSignposts.interval("sceneState") { stateProvider.sceneState(at: CACurrentMediaTime()) }
            let captureFrame = state.captureFrame ?? CaptureFrameGeometry.documentFrame
            let background = source?.backgroundImage(for: space, captureFrame: captureFrame)
                ?? CIImage(color: .black).cropped(to: space.pixelExtent)
            if stateProvider.wantsHistogram,
               let histogram = histogramSampler.sample(background, region: space.pixelRect(fromDesign: captureFrame),
                                                       at: CACurrentMediaTime()) {
                stateProvider.histogramSampled(histogram)
            }
            let composite = RenderSignposts.interval("Componer") {
                renderer.compose(backgroundPlacedOnCanvas: background, space: space, state: state,
                                 galleryPhoto: galleryPhotoSource?.latestPhoto)
            }

            // El lienzo se ancla arriba; si la vista es más alta que 720:1560, el sobrante queda en negro
            let anchoredToTop = composite.transformed(by: CGAffineTransform(translationX: 0, y: drawableSize.height - space.pixelExtent.height))
            let frame = anchoredToTop.composited(over: CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: drawableSize)))
            let destination = CIRenderDestination(width: Int(drawableSize.width), height: Int(drawableSize.height),
                                                  pixelFormat: view.colorPixelFormat, commandBuffer: commandBuffer) {
                drawable.texture
            }
            destination.colorSpace = outputColorSpace
            RenderSignposts.interval("Render CI") { _ = try? renderer.context.startTask(toRender: frame, to: destination) }
            RenderSignposts.interval("Present") {
                commandBuffer.present(drawable)
                commandBuffer.commit()
            }
        }
    }
}
