import CoreImage
import Metal
import QuartzCore
import SwiftUI
import UIKit

/// Dibuja el lienzo de diseño (720 × 1560 pt) escalado al ancho de la vista, a resolución nativa y a 60 fps.
/// El hilo principal solo calcula el estado de escena en cada refresco; componer, codificar y presentar ocurre en un hilo
/// de render propio, así que un fotograma lento no bloquea los toques ni SwiftUI.
struct MetalCompositeView: UIViewRepresentable {
    /// `nil` o sin fotogramas todavía (simulador, sin permiso de cámara): el fondo es negro.
    let source: BackgroundSource?
    var galleryPhotoSource: GalleryPhotoSource?
    let stateProvider: CameraSceneStateProvider

    func makeCoordinator() -> Coordinator {
        Coordinator(stateProvider: stateProvider)
    }

    func makeUIView(context: Context) -> CompositeLayerView {
        let coordinator = context.coordinator
        coordinator.renderLoop.updateSources(background: source, galleryPhoto: galleryPhotoSource)
        let view = CompositeLayerView(renderLoop: coordinator.renderLoop)
        coordinator.start()
        return view
    }

    func updateUIView(_ view: CompositeLayerView, context: Context) {
        context.coordinator.stateProvider = stateProvider
        context.coordinator.renderLoop.updateSources(background: source, galleryPhoto: galleryPhotoSource)
    }

    static func dismantleUIView(_ view: CompositeLayerView, coordinator: Coordinator) {
        coordinator.stop()
    }

    /// Lado del hilo principal: en cada refresco de pantalla deja el estado de escena para el hilo de render y recibe de
    /// vuelta el histograma.
    final class Coordinator: NSObject {
        var stateProvider: CameraSceneStateProvider
        let renderLoop = CompositeRenderLoop()
        private var displayLink: CADisplayLink?

        init(stateProvider: CameraSceneStateProvider) {
            self.stateProvider = stateProvider
            super.init()
            renderLoop.histogramSampled = { [weak self] histogram in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.stateProvider.histogramSampled(histogram) }
                }
            }
        }

        func start() {
            guard displayLink == nil else { return }
            publishState()
            let link = CADisplayLink(target: self, selector: #selector(displayLinkFired))
            link.preferredFrameRateRange = CompositeRenderLoop.frameRateRange
            link.add(to: .main, forMode: .common)
            displayLink = link
            renderLoop.start()
        }

        func stop() {
            displayLink?.invalidate()
            displayLink = nil
            renderLoop.stop()
        }

        @objc private func displayLinkFired() {
            publishState()
        }

        private func publishState() {
            let state = RenderSignposts.interval("sceneState") { stateProvider.sceneState(at: CACurrentMediaTime()) }
            renderLoop.publish(state, wantsHistogram: stateProvider.wantsHistogram)
        }
    }
}

/// Vista con una capa Metal propia. Ajusta el tamaño de los drawables a la vista y pausa el render fuera de pantalla
/// o con la app en segundo plano, donde Metal no admite trabajo de GPU.
final class CompositeLayerView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    private let renderLoop: CompositeRenderLoop
    private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
    private var isInBackground = UIApplication.shared.applicationState == .background

    init(renderLoop: CompositeRenderLoop) {
        self.renderLoop = renderLoop
        super.init(frame: .zero)
        isOpaque = true
        isUserInteractionEnabled = false
        backgroundColor = .black
        let layer = metalLayer
        layer.device = renderLoop.device
        layer.pixelFormat = CompositeRenderLoop.pixelFormat
        // Core Image escribe en el drawable desde sus kernels: no puede ser solo de render
        layer.framebufferOnly = false
        layer.isOpaque = true
        layer.maximumDrawableCount = 3
        renderLoop.attach(layer)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(applicationDidEnterBackground),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(applicationWillEnterForeground),
                           name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) no se usa")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.nativeScale ?? traitCollection.displayScale
        contentScaleFactor = scale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updatePause()
    }

    @objc private func applicationDidEnterBackground() {
        isInBackground = true
        updatePause()
    }

    @objc private func applicationWillEnterForeground() {
        isInBackground = false
        updatePause()
    }

    private func updatePause() {
        renderLoop.setPaused(window == nil || isInBackground)
    }
}

/// El hilo de render: un CAMetalDisplayLink en un hilo propio entrega un drawable por refresco; con él se compone el
/// último estado de escena publicado y se presenta.
// @unchecked: renderer, muestreador, cola y display link solo se usan en el hilo de render; lo que comparte con el
// hilo principal está en `shared`, tras `lock`.
nonisolated final class CompositeRenderLoop: NSObject, CAMetalDisplayLinkDelegate, @unchecked Sendable {
    static let pixelFormat = MTLPixelFormat.bgra8Unorm
    static let frameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)

    let device: MTLDevice
    /// Se llama desde la cola de Metal con cada histograma nuevo.
    var histogramSampled: (@Sendable (Histogram) -> Void)? {
        get { lock.withLock { shared.histogramSampled } }
        set { lock.withLock { shared.histogramSampled = newValue } }
    }

    private struct Shared {
        var state: CameraSceneState?
        var wantsHistogram = false
        var background: BackgroundSource?
        var galleryPhoto: GalleryPhotoSource?
        var layer: CAMetalLayer?
        var runLoop: CFRunLoop?
        var isPaused = false
        var isStopped = false
        var histogramSampled: (@Sendable (Histogram) -> Void)?
    }

    /// Lo que se compuso en el último fotograma presentado, para saltar los que no cambiarían nada
    /// (`RenderOptimizations.rendersOnlyOnChange`). Solo en el hilo de render.
    private struct PresentedFrame: Equatable {
        var state: CameraSceneState
        var drawableSize: CGSize
        var backgroundSerial: UInt64
        var galleryPhotoIdentifier: String?
    }
    private var lastPresentedFrame: PresentedFrame?

    private let lock = NSLock()
    private var shared = Shared()
    private let commandQueue: MTLCommandQueue
    private let renderer: CameraCompositeRenderer
    private let outputColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private let histogramSampler: HistogramSampler
    private var displayLink: CAMetalDisplayLink?
    private var thread: Thread?
    private let bakeQueue: DispatchQueue

    override init() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            preconditionFailure("Metal no disponible")
        }
        self.device = device
        commandQueue = queue
        renderer = CameraCompositeRenderer(device: device, optimizations: .fromDefaults())
        histogramSampler = HistogramSampler(context: renderer.liveContext, commandQueue: queue)
        // El fotograma no espera a ningún horneado: la escena y los símbolos de la app se preparan aparte
        let bakeQueue = DispatchQueue(label: "Freyja.horneado", qos: .userInitiated)
        self.bakeQueue = bakeQueue
        renderer.bakeQueue = bakeQueue
        super.init()
    }

    // MARK: - Desde el hilo principal

    func attach(_ layer: CAMetalLayer) {
        lock.withLock { shared.layer = layer }
    }

    func updateSources(background: BackgroundSource?, galleryPhoto: GalleryPhotoSource?) {
        lock.withLock {
            shared.background = background
            shared.galleryPhoto = galleryPhoto
        }
    }

    func publish(_ state: CameraSceneState, wantsHistogram: Bool) {
        lock.withLock {
            shared.state = state
            shared.wantsHistogram = wantsHistogram
        }
    }

    func start() {
        guard thread == nil else { return }
        let thread = Thread { [self] in runRenderThread() }
        thread.name = "Freyja.render"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    func stop() {
        let (runLoop, wasPaused) = lock.withLock {
            let wasPaused = shared.isPaused
            shared.isStopped = true
            shared.isPaused = false
            return (shared.runLoop, wasPaused)
        }
        // Una cola suspendida no se puede liberar
        if wasPaused { bakeQueue.resume() }
        guard let runLoop else { return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) { [self] in
            displayLink?.invalidate()
            displayLink = nil
            CFRunLoopStop(CFRunLoopGetCurrent())
        }
        CFRunLoopWakeUp(runLoop)
    }

    func setPaused(_ isPaused: Bool) {
        let (runLoop, changed) = lock.withLock {
            let changed = shared.isPaused != isPaused
            shared.isPaused = isPaused
            return (shared.runLoop, changed)
        }
        // En segundo plano Metal no admite trabajo de GPU: un horneado que se lanzara entonces fallaría y quedaría guardado
        // mal en la caché. La cola se detiene (el horneado en curso termina) y sigue al volver
        if changed {
            isPaused ? bakeQueue.suspend() : bakeQueue.resume()
        }
        guard let runLoop else { return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) { [self] in
            displayLink?.isPaused = isPaused
        }
        CFRunLoopWakeUp(runLoop)
    }

    // MARK: - Hilo de render

    private func runRenderThread() {
        guard let layer = lock.withLock({ shared.layer }) else { return }
        let link = CAMetalDisplayLink(metalLayer: layer)
        link.delegate = self
        link.preferredFrameRateRange = Self.frameRateRange
        let isStopped = lock.withLock {
            shared.runLoop = CFRunLoopGetCurrent()
            link.isPaused = shared.isPaused
            return shared.isStopped
        }
        guard !isStopped else { return }
        link.add(to: .current, forMode: .default)
        displayLink = link
        // Vuelve cuando `stop` invalida el display link y para el bucle
        CFRunLoopRun()
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        render(to: update.drawable)
    }

    private func render(to drawable: CAMetalDrawable) {
        let snapshot = lock.withLock { shared }
        let texture = drawable.texture
        let drawableSize = CGSize(width: texture.width, height: texture.height)
        guard let state = snapshot.state, drawableSize.width > 0, drawableSize.height > 0,
              let commandBuffer = commandQueue.makeCommandBuffer() else { return }
        commandBuffer.label = "Freyja fotograma"

        let canvasSize = CameraStyleSheet.canvasSize
        let space = DesignSpace(pixelsPerPoint: drawableSize.width / canvasSize.width, canvasSize: canvasSize)
        // Sin fotograma se compone igual sobre negro: la interfaz se ve desde el primer momento
        let captureFrame = state.captureFrame ?? CaptureFrameGeometry.documentFrame
        let galleryPhoto = snapshot.galleryPhoto?.latestPhoto
        var presented: PresentedFrame?
        // Sin fuente, el fondo negro no cambia nunca (serie 0); una fuente que no sabe su serie se compone siempre
        let backgroundSerial: UInt64? = snapshot.background == nil ? 0 : snapshot.background?.frameSerial
        if renderer.optimizations.rendersOnlyOnChange, let serial = backgroundSerial {
            presented = PresentedFrame(state: state, drawableSize: drawableSize, backgroundSerial: serial,
                                       galleryPhotoIdentifier: galleryPhoto?.identifier)
            // Nada cambió y el anterior salió completo: la pantalla ya muestra este fotograma
            if presented == lastPresentedFrame, renderer.lastFrameIsComplete { return }
        }
        let background = snapshot.background?.backgroundImage(for: space, captureFrame: captureFrame)
            ?? CIImage(color: .black).cropped(to: space.pixelExtent)
        if snapshot.wantsHistogram, let histogramSampled = snapshot.histogramSampled {
            histogramSampler.sample(background, region: space.pixelRect(fromDesign: captureFrame), at: CACurrentMediaTime(),
                                    completion: histogramSampled)
        }
        let composite = RenderSignposts.interval("Componer") {
            renderer.compose(backgroundPlacedOnCanvas: background, space: space, state: state, galleryPhoto: galleryPhoto)
        }
        lastPresentedFrame = presented

        // El lienzo se ancla arriba; si la vista es más alta que 720:1560, el sobrante queda en negro
        let anchoredToTop = composite.transformed(by: CGAffineTransform(translationX: 0, y: drawableSize.height - space.pixelExtent.height))
        let frame = anchoredToTop.composited(over: CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: drawableSize)))
        let destination = CIRenderDestination(width: texture.width, height: texture.height,
                                              pixelFormat: texture.pixelFormat, commandBuffer: commandBuffer) {
            texture
        }
        destination.colorSpace = outputColorSpace
        RenderSignposts.interval("Render CI") { _ = try? renderer.liveContext.startTask(toRender: frame, to: destination) }
        RenderSignposts.interval("Present") {
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }
    }
}
