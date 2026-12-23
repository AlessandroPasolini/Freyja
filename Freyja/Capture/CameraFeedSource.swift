import AVFoundation
import CoreImage
import CoreLocation
import Foundation
import ImageIO
import os
import Photos

/// Qué hace el obturador.
nonisolated enum CaptureMode: String, CaseIterable, Hashable, Sendable {
    case photo
    case video
}

/// Lo que la pantalla puede pedir a la cámara. Las fotos y los vídeos terminados se guardan en Fotos.
/// `rotationAngle` es el giro, en grados, que deja el resultado derecho para el teléfono en la orientación actual
/// (90 = vertical, 0 = horizontal girado a la izquierda, 180 = horizontal girado a la derecha), como `videoRotationAngle`.
/// `nonisolated`: la cámara la cumple fuera del hilo principal y reparte el trabajo en sus propias colas.
nonisolated protocol MediaCapturing: AnyObject {
    func setCaptureMode(_ mode: CaptureMode)
    /// Zoom en factores del gran angular (1 = 24 mm), como lo muestra la escala; la cámara lo traduce al de su dispositivo.
    func setZoomFactor(_ factor: CGFloat)
    func capturePhoto(rotationAngle: CGFloat)
    func startRecording(rotationAngle: CGFloat)
    func stopRecording()
    /// En pausa no se escribe nada; al reanudar, el vídeo sigue sin hueco.
    func setRecordingPaused(_ isPaused: Bool)
    func setFlashMode(_ mode: FlashMode)
    func setLivePhotoEnabled(_ isEnabled: Bool)
    /// Filtro y proporción (lado largo entre corto) de lo que se guarda, igual que lo que muestra la vista previa.
    func setOutputLook(_ look: OutputLook)
    /// Ubicación en los metadatos. Activarla pide el permiso de ubicación la primera vez.
    func setLocationTaggingEnabled(_ isEnabled: Bool)
    /// Si los vídeos llevarán sonido: hace falta el permiso de micrófono, que no es obligatorio.
    var canRecordAudio: Bool { get }
}

/// Lo que se aplica a cada foto y a cada fotograma de vídeo antes de guardarlo.
nonisolated struct OutputLook: Equatable, Sendable {
    var filter = CameraFilter.original
    var longToShort: CGFloat = AspectRatioOption.film35.longToShort
}

/// Cámara trasera y micrófono. Los fotogramas son el fondo de la pantalla, escalados para cubrir el lienzo (aspect fill)
/// sin recortar lo que sobresale, y también lo que se graba en vídeo.
/// Sale del aislamiento en el hilo principal: AVFoundation entrega los fotogramas en su propia cola. El estado de la sesión
/// solo se toca en `sessionQueue`; el del fotograma, con `frameLock`; la grabación, solo en `outputQueue`.
nonisolated final class CameraFeedSource: NSObject, BackgroundSource, MediaCapturing, @unchecked Sendable,
                                          AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate,
                                          AVCapturePhotoCaptureDelegate {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Freyja", category: "Captura")
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "camera.session")
    /// Vídeo y audio llegan por la misma cola: así la grabación no necesita cerrojo.
    private let outputQueue = DispatchQueue(label: "camera.frames")
    /// AVCapturePhotoOutput no deja elegir la cola de sus delegados y los llama en el hilo principal: el recorte, el filtro,
    /// la codificación HEIF/JPEG y el guardado se hacen aquí, en orden de llegada.
    private let photoQueue = DispatchQueue(label: "camera.photos", qos: .userInitiated)
    private let frameLock = NSLock()
    private var latestFrame: CIImage?
    private var latestFrameSerial: UInt64 = 0
    /// Fotos en curso, por `uniqueID` de sus ajustes: la imagen y el vídeo de la Live Photo llegan por separado.
    private let pendingLock = NSLock()
    private var pendingPhotos: [Int64: PendingPhoto] = [:]
    /// También bajo `pendingLock`.
    private var photoCapturedHandler: (@Sendable (Data) -> Void)?

    // Solo en sessionQueue
    private var isConfigured = false
    private var captureMode = CaptureMode.photo
    private var videoDevice: AVCaptureDevice?
    /// Zoom del dispositivo que corresponde a 1× (24 mm): en una cámara virtual con ultra gran angular, el factor en que
    /// pasa al gran angular, porque su 1 es el ultra gran angular.
    private var wideLensDeviceZoom: CGFloat = 1
    private var requestedZoom: CGFloat = 1
    /// Quién recibe las lentes y los límites del zoom; se le avisa de nuevo cada vez que cambian (formato, modo, límites).
    private var lensLayoutHandler: (@MainActor @Sendable (LensLayout) -> Void)?
    private var publishedLensLayout: LensLayout?
    private var zoomLimitObservations: [NSKeyValueObservation] = []
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private var hasAudio = false
    private var flashMode = FlashMode.off
    private var isLivePhotoEnabled = true
    private var look = OutputLook()
    private var isRecording = false

    // Solo en outputQueue
    private var recorder: MovieRecorder?

    private let locationTagger = LocationTagger()

    /// Recibe cada foto terminada, con el filtro y el recorte aplicados, para que la miniatura de la galería la muestre sin
    /// leer la fototeca. Llega en la cola de procesado de fotos, fuera del hilo principal.
    func onPhotoCaptured(_ handler: @escaping @Sendable (Data) -> Void) {
        pendingLock.withLock { photoCapturedHandler = handler }
    }

    /// Pide al arrancar la cámara y el micrófono, uno tras otro, y avisa en el hilo principal de la respuesta de la cámara,
    /// la única imprescindible: sin micrófono los vídeos se graban sin sonido. Con la cámara arranca la sesión.
    /// `lensLayout` recibe, también en el hilo principal, las lentes de la cámara elegida en cuanto está configurada.
    func start(cameraAccess: @escaping @MainActor @Sendable (Bool) -> Void,
               lensLayout: @escaping @MainActor @Sendable (LensLayout) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] videoGranted in
            // El micrófono se pide al contestar la cámara: dos diálogos de permiso a la vez se taparían
            AVCaptureDevice.requestAccess(for: .audio) { microphoneGranted in
                Task { @MainActor in cameraAccess(videoGranted) }
                guard videoGranted else { return }
                self?.startSessionOnQueue(withAudio: microphoneGranted, lensLayout: lensLayout)
            }
        }
    }

    var canRecordAudio: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    func setLocationTaggingEnabled(_ isEnabled: Bool) {
        let tagger = locationTagger
        Task { @MainActor in tagger.setEnabled(isEnabled) }
    }

    func stop() {
        stopRecording()
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    // MARK: - BackgroundSource

    /// El recorte de la toma cae exactamente sobre `captureFrame`; el resto del fotograma sigue alrededor, bajo las barras.
    /// Debajo va el fotograma cubriendo el lienzo, para que el cristal esmerilado nunca desenfoque negro.
    func backgroundImage(for space: DesignSpace, captureFrame: CGRect) -> CIImage? {
        frameLock.lock()
        let currentFrame = latestFrame
        frameLock.unlock()
        guard let frame = currentFrame else { return nil }
        let canvas = space.pixelExtent
        let fillScale = max(canvas.width / frame.extent.width, canvas.height / frame.extent.height)
        let filled = Self.place(frame, region: frame.extent, scale: fillScale, at: CGPoint(x: canvas.midX, y: canvas.midY))
        let target = space.pixelRect(fromDesign: captureFrame)
        guard target.width > 0, target.height > 0 else { return filled }
        let crop = CaptureFrameGeometry.centeredCrop(of: frame.extent, longToShort: target.height / target.width)
        let placed = Self.place(frame, region: crop, scale: target.width / crop.width, at: CGPoint(x: target.midX, y: target.midY))
        return placed.composited(over: filled)
    }

    private static func place(_ image: CIImage, region: CGRect, scale: CGFloat, at center: CGPoint) -> CIImage {
        image.transformed(by: CGAffineTransform(translationX: -region.midX, y: -region.midY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
    }

    // MARK: - MediaCapturing

    func setCaptureMode(_ mode: CaptureMode) {
        sessionQueue.async { [self] in
            captureMode = mode
            guard isConfigured else { return }
            session.beginConfiguration()
            applyPreset()
            enableLivePhotoIfSupported()
            session.commitConfiguration()
            // El preajuste cambia el formato activo: el dispositivo vuelve a su zoom mínimo (el ultra gran angular) y los
            // límites pueden ser otros. Sin esto la vista quedaba en 0,5× con la escala marcando el zoom de antes
            publishLensLayout()
            applyZoom()
        }
    }

    func setFlashMode(_ mode: FlashMode) {
        sessionQueue.async { [self] in
            flashMode = mode
            applyTorch()
        }
    }

    func setLivePhotoEnabled(_ isEnabled: Bool) {
        sessionQueue.async { [self] in isLivePhotoEnabled = isEnabled }
    }

    func setOutputLook(_ look: OutputLook) {
        sessionQueue.async { [self] in self.look = look }
    }

    func setZoomFactor(_ factor: CGFloat) {
        sessionQueue.async { [self] in
            requestedZoom = factor
            applyZoom()
        }
    }

    private func applyZoom() {
        guard let device = videoDevice, (try? device.lockForConfiguration()) != nil else { return }
        let deviceZoom = requestedZoom * wideLensDeviceZoom
        device.videoZoomFactor = min(max(deviceZoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
        device.unlockForConfiguration()
    }

    /// Calcula las lentes y los límites con el formato y los límites actuales y, si cambiaron, avisa al modelo.
    /// Solo en sessionQueue.
    private func publishLensLayout() {
        guard let device = videoDevice, let handler = lensLayoutHandler else { return }
        let layout = Self.lensLayout(of: device, wideLensDeviceZoom: wideLensDeviceZoom)
        Self.logger.info("""
            Zoom: \(device.deviceType.rawValue, privacy: .public) mín \(device.minAvailableVideoZoomFactor) \
            máx \(device.maxAvailableVideoZoomFactor) formato \(device.activeFormat.videoMaxZoomFactor) \
            cambios \(device.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue)) \
            multiplicador \(device.displayVideoZoomFactorMultiplier) → escala hasta \(layout.maximumZoom)×
            """)
        guard layout != publishedLensLayout else { return }
        publishedLensLayout = layout
        Task { @MainActor in handler(layout) }
    }

    /// Los límites del zoom del dispositivo cambian al cambiar de formato y pueden cambiar con la sesión en marcha (por
    /// ejemplo, si el sistema los restringe un tiempo): cada cambio se lleva a la escala y al zoom aplicado.
    private func observeZoomLimits(of device: AVCaptureDevice) {
        let changed: @Sendable () -> Void = { [weak self] in
            guard let self else { return }
            sessionQueue.async {
                self.publishLensLayout()
                self.applyZoom()
            }
        }
        zoomLimitObservations = [
            device.observe(\.maxAvailableVideoZoomFactor) { _, _ in changed() },
            device.observe(\.minAvailableVideoZoomFactor) { _, _ in changed() },
            device.observe(\.activeFormat) { _, _ in changed() },
        ]
    }

    func capturePhoto(rotationAngle: CGFloat) {
        sessionQueue.async { [self] in
            guard isConfigured, session.isRunning else { return }
            if let connection = photoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(rotationAngle) {
                connection.videoRotationAngle = rotationAngle
            }
            let isHEIF = photoOutput.availablePhotoCodecTypes.contains(.hevc)
            let settings = isHEIF ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc]) : AVCapturePhotoSettings()
            let flash: AVCaptureDevice.FlashMode = switch flashMode {
            // Con la linterna ya encendida el flash sobra
            case .off, .torch: .off
            case .automatic: .auto
            case .onCapture: .on
            }
            if photoOutput.supportedFlashModes.contains(flash) { settings.flashMode = flash }
            if isLivePhotoEnabled, captureMode == .photo, photoOutput.isLivePhotoCaptureEnabled {
                settings.livePhotoMovieFileURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
            }
            pendingLock.withLock { pendingPhotos[settings.uniqueID] = PendingPhoto(look: look, isHEIF: isHEIF) }
            photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func startRecording(rotationAngle: CGFloat) {
        sessionQueue.async { [self] in
            guard isConfigured, session.isRunning,
                  var videoSettings = videoOutput.recommendedVideoSettingsForAssetWriter(writingTo: .mov) else { return }
            isRecording = true
            applyTorch()
            let frameExtent = frameLock.withLock { latestFrame?.extent }
            let processor = frameExtent.flatMap { VideoFrameProcessor(frameExtent: $0, look: look) }
            if let processor {
                videoSettings[AVVideoWidthKey] = processor.width
                videoSettings[AVVideoHeightKey] = processor.height
            }
            let audioSettings = hasAudio ? audioOutput.recommendedAudioSettingsForAssetWriter(writingTo: .mov) : nil
            // Los fotogramas ya llegan en vertical (girados 90°): el resto del giro va en la pista, sin rotar cada fotograma
            let transform = CGAffineTransform(rotationAngle: (rotationAngle - 90) * .pi / 180)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
            outputQueue.async { [self] in
                guard recorder == nil else { return }
                recorder = try? MovieRecorder(url: url, videoSettings: videoSettings, audioSettings: audioSettings, transform: transform,
                                              processor: processor)
            }
        }
    }

    func stopRecording() {
        sessionQueue.async { [self] in
            isRecording = false
            applyTorch()
        }
        outputQueue.async { [self] in
            guard let finishing = recorder else { return }
            recorder = nil
            let location = locationTagger.currentLocation
            finishing.finish { url in
                if let url { PhotoLibrarySaver.saveVideo(at: url, location: location) }
            }
        }
    }

    func setRecordingPaused(_ isPaused: Bool) {
        outputQueue.async { [self] in recorder?.setPaused(isPaused) }
    }

    // MARK: - Delegados de AVFoundation

    var frameSerial: UInt64? { frameLock.withLock { latestFrameSerial } }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output is AVCaptureAudioDataOutput {
            recorder?.appendAudio(sampleBuffer)
            return
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        frameLock.lock()
        latestFrame = image
        latestFrameSerial &+= 1
        frameLock.unlock()
        recorder?.appendVideo(sampleBuffer)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        let id = photo.resolvedSettings.uniqueID
        photoQueue.async { [self] in
            guard let pending = pendingLock.withLock({ pendingPhotos[id] }) else { return }
            let processed = CaptureSignposts.interval("PhotoLook") { PhotoLook.apply(pending.look, to: data, asHEIF: pending.isHEIF) } ?? data
            pendingLock.withLock { pendingPhotos[id]?.photoData = processed }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL, duration: CMTime,
                     photoDisplayTime: CMTime, resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        guard error == nil else { return }
        pendingLock.withLock { pendingPhotos[resolvedSettings.uniqueID]?.livePhotoMovie = outputFileURL }
    }

    /// Llega la última: la foto (y su vídeo, si es Live Photo) se guarda junta en un solo elemento de Fotos.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: (any Error)?) {
        // En la misma cola que el procesado: llega después de él, con la foto ya recortada y filtrada
        let id = resolvedSettings.uniqueID
        photoQueue.async { [self] in finishCapture(id) }
    }

    private func finishCapture(_ id: Int64) {
        guard let pending = pendingLock.withLock({ pendingPhotos.removeValue(forKey: id) }) else { return }
        guard let data = pending.photoData else {
            if let movie = pending.livePhotoMovie { try? FileManager.default.removeItem(at: movie) }
            return
        }
        PhotoLibrarySaver.savePhoto(data, fileExtension: pending.isHEIF ? "heic" : "jpg", livePhotoMovie: pending.livePhotoMovie,
                                    location: locationTagger.currentLocation)
        let handler = pendingLock.withLock { photoCapturedHandler }
        handler?(data)
    }

    // MARK: - Configuración

    private func startSessionOnQueue(withAudio: Bool, lensLayout: @escaping @MainActor @Sendable (LensLayout) -> Void) {
        sessionQueue.async { [self] in
            lensLayoutHandler = lensLayout
            guard configureIfNeeded(withAudio: withAudio) else { return }
            publishLensLayout()
            if !session.isRunning { session.startRunning() }
            // Con la sesión en marcha los límites ya son los definitivos
            publishLensLayout()
            applyZoom()
        }
    }

    /// La cámara trasera con más lentes: el sistema cambia de lente al hacer zoom, como en la cámara de Apple.
    private static func bestBackCamera() -> AVCaptureDevice? {
        let preferred: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera,
                                                      .builtInWideAngleCamera]
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: preferred, mediaType: .video, position: .back)
        return preferred.lazy.compactMap { type in discovery.devices.first { $0.deviceType == type } }.first
    }

    private static func hasUltraWide(_ device: AVCaptureDevice) -> Bool {
        device.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
    }

    /// Factor del dispositivo que se muestra como 1× (24 mm). El sistema lo da con `displayVideoZoomFactorMultiplier`
    /// (0,5 en una cámara virtual con ultra gran angular: su 1 es el 0,5×); si no, el primer cambio de lente.
    private static func wideLensDeviceZoom(of device: AVCaptureDevice) -> CGFloat {
        let multiplier = device.displayVideoZoomFactorMultiplier
        if multiplier > 0, multiplier.isFinite { return 1 / multiplier }
        guard hasUltraWide(device), let first = device.virtualDeviceSwitchOverVideoZoomFactors.first else { return 1 }
        return CGFloat(truncating: first)
    }

    private static func lensLayout(of device: AVCaptureDevice, wideLensDeviceZoom: CGFloat) -> LensLayout {
        let hasTelephoto = device.constituentDevices.contains { $0.deviceType == .builtInTelephotoCamera }
        let telephotoZoom = hasTelephoto
            ? device.virtualDeviceSwitchOverVideoZoomFactors.last.map { Double(truncating: $0) / Double(wideLensDeviceZoom) }
            : nil
        let deviceMaximum = Double(device.maxAvailableVideoZoomFactor / wideLensDeviceZoom)
        return LensLayout.make(hasUltraWide: hasUltraWide(device), telephotoZoom: telephotoZoom,
                               maximumZoom: min(Double(CameraMotionTokens.maximumZoomFactor), deviceMaximum))
    }

    private func configureIfNeeded(withAudio: Bool) -> Bool {
        if isConfigured { return true }
        guard let device = Self.bestBackCamera(),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        applyPreset()
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        videoDevice = device

        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: outputQueue)
        guard session.canAddOutput(videoOutput) else { return false }
        session.addOutput(videoOutput)
        // Retrato: el sensor entrega en apaisado; se rota en origen para no transformar cada fotograma
        if let connection = videoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality
            enableLivePhotoIfSupported()
        }

        if withAudio { addAudioIfPossible() }
        isConfigured = true
        // Se empieza en 1× (24 mm), no en el ultra gran angular de la cámara virtual
        wideLensDeviceZoom = Self.wideLensDeviceZoom(of: device)
        observeZoomLimits(of: device)
        applyZoom()
        applyTorch()
        return true
    }

    /// Solo en sessionQueue, dentro de una configuración de la sesión.
    private func addAudioIfPossible() {
        guard let microphone = AVCaptureDevice.default(for: .audio),
              let audioInput = try? AVCaptureDeviceInput(device: microphone), session.canAddInput(audioInput) else { return }
        session.addInput(audioInput)
        audioOutput.setSampleBufferDelegate(self, queue: outputQueue)
        if session.canAddOutput(audioOutput) {
            session.addOutput(audioOutput)
            hasAudio = true
        }
    }

    /// Solo el preajuste de foto admite Live Photo; al volver del modo vídeo se activa de nuevo. Cada foto decide si la usa.
    private func enableLivePhotoIfSupported() {
        if photoOutput.isLivePhotoCaptureSupported { photoOutput.isLivePhotoCaptureEnabled = true }
    }

    /// Linterna: siempre en modo linterna; al grabar, encendida con «al disparar» y a criterio del sistema con «automático».
    private func applyTorch() {
        guard let device = videoDevice, device.hasTorch else { return }
        let torch: AVCaptureDevice.TorchMode = switch flashMode {
        case .torch: .on
        case .onCapture: isRecording ? .on : .off
        case .automatic: isRecording ? .auto : .off
        case .off: .off
        }
        guard device.isTorchModeSupported(torch), device.torchMode != torch, (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = torch
        device.unlockForConfiguration()
    }

    /// Foto: la resolución completa del sensor. Vídeo: el preajuste de grabación.
    private func applyPreset() {
        let preset: AVCaptureSession.Preset = captureMode == .photo ? .photo : .high
        if session.canSetSessionPreset(preset) { session.sessionPreset = preset }
    }
}

/// Escribe un vídeo con audio a partir de las muestras de la sesión. Solo se usa desde la cola de salida de la cámara.
nonisolated private final class MovieRecorder {
    private let url: URL
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput.SampleBufferReceiver
    private let audio: AVAssetWriterInput.SampleBufferReceiver?
    private let processor: VideoFrameProcessor?
    private var hasStartedSession = false
    private var isPaused = false
    /// Al reanudar, el hueco se mide con el primer fotograma; hasta entonces no se escribe audio.
    private var isWaitingForResumeFrame = false
    /// Suma de las pausas: se resta a las marcas de tiempo para que el vídeo siga sin saltos.
    private var pausedDuration = CMTime.zero
    private var lastVideoTime: CMTime?
    private var lastVideoDuration = CMTime(value: 1, timescale: 30)

    init(url: URL, videoSettings: [String: Any], audioSettings: [String: Any]?, transform: CGAffineTransform,
         processor: VideoFrameProcessor?) throws {
        self.url = url
        self.processor = processor
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.transform = transform
        video = writer.inputReceiver(for: videoInput)
        audio = audioSettings.map { writer.inputReceiver(for: AVAssetWriterInput(mediaType: .audio, outputSettings: $0)) }
        try writer.start()
        self.writer = writer
    }

    /// Con `appendImmediately`, si el codificador va atrasado se pierde ese fotograma en lugar de bloquear la cámara.
    func appendVideo(_ sampleBuffer: CMSampleBuffer) {
        guard !isPaused else { return }
        let time = sampleBuffer.presentationTimeStamp
        // El vídeo empieza con el primer fotograma; el audio anterior se descarta
        if !hasStartedSession {
            writer.startSession(atSourceTime: time)
            hasStartedSession = true
        }
        // Primer fotograma tras una pausa: lo que pasó desde el último escrito, menos un fotograma, es hueco
        if isWaitingForResumeFrame, let last = lastVideoTime {
            pausedDuration = pausedDuration + (time - last) - lastVideoDuration
            isWaitingForResumeFrame = false
        }
        if let last = lastVideoTime, time > last { lastVideoDuration = time - last }
        lastVideoTime = time
        // Con filtro o recorte se escribe el fotograma procesado; si no se pudo procesar, se pierde ese fotograma
        guard let frame = processor.map({ $0.process(sampleBuffer) }) ?? sampleBuffer,
              let shifted = Self.shifted(frame, by: pausedDuration) else { return }
        _ = try? video.appendImmediately(CMReadySampleBuffer(unsafeBuffer: shifted))
    }

    func appendAudio(_ sampleBuffer: CMSampleBuffer) {
        guard hasStartedSession, !isPaused, !isWaitingForResumeFrame, let audio,
              let shifted = Self.shifted(sampleBuffer, by: pausedDuration) else { return }
        _ = try? audio.appendImmediately(CMReadySampleBuffer(unsafeBuffer: shifted))
    }

    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if !paused { isWaitingForResumeFrame = lastVideoTime != nil }
    }

    /// Copia de la muestra con sus marcas de tiempo adelantadas `offset`. Sin pausas previas, la misma muestra.
    private static func shifted(_ buffer: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        guard offset > .zero else { return buffer }
        var count: CMItemCount = 0
        CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
        guard count > 0 else { return buffer }
        var timings = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: count, arrayToFill: &timings, entriesNeededOut: &count)
        for index in timings.indices {
            timings[index].presentationTimeStamp = timings[index].presentationTimeStamp - offset
            if timings[index].decodeTimeStamp.isValid { timings[index].decodeTimeStamp = timings[index].decodeTimeStamp - offset }
        }
        var copy: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: buffer, sampleTimingEntryCount: count,
                                              sampleTimingArray: &timings, sampleBufferOut: &copy)
        return copy
    }

    func finish(completion: @escaping @Sendable (URL?) -> Void) {
        guard hasStartedSession else {
            writer.cancelWriting()
            completion(nil)
            return
        }
        video.finish()
        audio?.finish()
        let writer = writer, url = url
        Task {
            await writer.finishWriting()
            completion(writer.status == .completed ? url : nil)
        }
    }
}

/// Guarda en Fotos con permiso de solo añadir: la app no lee la fototeca.
nonisolated private enum PhotoLibrarySaver {
    /// Con `livePhotoMovie`, el vídeo va emparejado a la foto: Fotos los guarda como una Live Photo.
    static func savePhoto(_ data: Data, fileExtension: String, livePhotoMovie: URL? = nil, location: CLLocation?) {
        guard let livePhotoMovie else {
            save({ request in request.addResource(with: .photo, data: data, options: nil) }, location: location,
                 fallback: { _ = FilesFallback.store(data, fileExtension: fileExtension) })
            return
        }
        let options = PHAssetResourceCreationOptions()
        options.shouldMoveFile = true
        save({ request in
            request.addResource(with: .photo, data: data, options: nil)
            request.addResource(with: .pairedVideo, fileURL: livePhotoMovie, options: options)
        }, location: location, fallback: {
            // Mismo nombre para la foto y su vídeo: así se reconocen como pareja en Archivos
            let baseName = FilesFallback.store(data, fileExtension: fileExtension)
            FilesFallback.move(livePhotoMovie, baseName: baseName)
        }, cleanup: { try? FileManager.default.removeItem(at: livePhotoMovie) })
    }

    static func saveVideo(at url: URL, location: CLLocation?) {
        let options = PHAssetResourceCreationOptions()
        // Fotos se queda con el archivo temporal en lugar de copiarlo
        options.shouldMoveFile = true
        save({ request in request.addResource(with: .video, fileURL: url, options: options) }, location: location,
             fallback: { FilesFallback.move(url) }, cleanup: { try? FileManager.default.removeItem(at: url) })
    }

    /// `location`: solo si el usuario activó la ubicación; va en los metadatos del elemento de Fotos. `fallback` guarda la
    /// captura en Archivos si no hay permiso para añadir a Fotos o si Fotos no la acepta: la captura nunca se pierde.
    private static func save(_ addResource: @escaping @Sendable (PHAssetCreationRequest) -> Void, location: CLLocation?,
                             fallback: @escaping @Sendable () -> Void, cleanup: @escaping @Sendable () -> Void = {}) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                fallback()
                cleanup()
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                addResource(request)
                if let location { request.location = location }
            }, completionHandler: { isSaved, _ in
                if !isSaved { fallback() }
                cleanup()
            })
        }
    }
}

/// Carpeta de Freyja en Archivos (En mi iPhone › Freyja), visible por `UIFileSharingEnabled` y
/// `LSSupportsOpeningDocumentsInPlace`. Es el destino cuando Fotos no está disponible.
nonisolated private enum FilesFallback {
    /// Devuelve el nombre base usado, para guardar el vídeo de una Live Photo junto a su foto.
    @discardableResult
    static func store(_ data: Data, fileExtension: String) -> String {
        let baseName = uniqueBaseName()
        let destination = URL.documentsDirectory.appendingPathComponent(baseName).appendingPathExtension(fileExtension)
        try? data.write(to: destination, options: .atomic)
        return baseName
    }

    static func move(_ file: URL, baseName: String? = nil) {
        let destination = URL.documentsDirectory.appendingPathComponent(baseName ?? uniqueBaseName())
            .appendingPathExtension(file.pathExtension)
        try? FileManager.default.moveItem(at: file, to: destination)
    }

    /// Fecha y hora con milisegundos: los archivos se ordenan como el carrete y las ráfagas no chocan.
    private static func uniqueBaseName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
        return "Freyja " + formatter.string(from: .now)
    }
}

/// Foto en curso: lo que se le aplica y lo que va llegando de ella.
nonisolated private struct PendingPhoto {
    let look: OutputLook
    let isHEIF: Bool
    var photoData: Data?
    var livePhotoMovie: URL?
}

/// Recorte a la proporción elegida y filtro, sobre la foto ya derecha. Sin nada que aplicar devuelve los datos tal cual,
/// con todo lo que guarda la cámara. Al reescribirla conserva los metadatos (también el identificador que la empareja con
/// el vídeo de la Live Photo); el vídeo de la Live Photo se guarda sin recortar ni filtrar.
nonisolated private enum PhotoLook {
    private static let context = CIContext(options: [.name: "PhotoLook"])

    static func apply(_ look: OutputLook, to data: Data, asHEIF: Bool) -> Data? {
        guard let source = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return nil }
        let crop = CaptureFrameGeometry.centeredCrop(of: source.extent, longToShort: look.longToShort).integral.intersection(source.extent)
        let needsCrop = abs(crop.width - source.extent.width) > 1 || abs(crop.height - source.extent.height) > 1
        guard needsCrop || look.filter.coreImageName != nil else { return data }
        var image = source.cropped(to: crop)
        if let name = look.filter.coreImageName { image = image.applyingFilter(name) }
        image = image.transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
        // La orientación ya está aplicada a los píxeles
        var properties = source.properties
        properties[kCGImagePropertyOrientation as String] = 1
        if var tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            properties[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        image = image.settingProperties(properties)
        let colorSpace = source.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        return asHEIF
            ? context.heifRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace, options: [:])
            : context.jpegRepresentation(of: image, colorSpace: colorSpace, options: [:])
    }
}

/// Recorta y filtra los fotogramas del vídeo. Solo existe si hay algo que aplicar; se usa solo en la cola de salida.
nonisolated final class VideoFrameProcessor {
    let width: Int
    let height: Int
    private let crop: CGRect
    private let filter: CameraFilter
    private let pool: CVPixelBufferPool
    private let context = CIContext(options: [.name: "VideoLook", .cacheIntermediates: false])
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    init?(frameExtent: CGRect, look: OutputLook) {
        let crop = CaptureFrameGeometry.centeredCrop(of: frameExtent, longToShort: look.longToShort)
        let needsCrop = abs(crop.width - frameExtent.width) > 1 || abs(crop.height - frameExtent.height) > 1
        guard needsCrop || look.filter.coreImageName != nil else { return nil }
        // Los codificadores piden dimensiones pares
        let width = Int(crop.width / 2) * 2, height = Int(crop.height / 2) * 2
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ]
        var pool: CVPixelBufferPool?
        guard width > 0, height > 0,
              CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool) == kCVReturnSuccess, let pool else { return nil }
        self.width = width
        self.height = height
        self.crop = CGRect(x: crop.midX - CGFloat(width) / 2, y: crop.midY - CGFloat(height) / 2, width: CGFloat(width), height: CGFloat(height))
        self.filter = look.filter
        self.pool = pool
    }

    func process(_ sampleBuffer: CMSampleBuffer) -> CMSampleBuffer? {
        guard let input = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        var image = CIImage(cvPixelBuffer: input).cropped(to: crop)
        if let name = filter.coreImageName { image = image.applyingFilter(name) }
        image = image.transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
        var output: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &output) == kCVReturnSuccess, let output else { return nil }
        context.render(image, to: output, bounds: CGRect(x: 0, y: 0, width: width, height: height), colorSpace: colorSpace)
        var format: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: output, formatDescriptionOut: &format) == noErr,
              let format else { return nil }
        var timing = CMSampleTimingInfo(duration: CMSampleBufferGetDuration(sampleBuffer),
                                        presentationTimeStamp: CMSampleBufferGetPresentationTimeStamp(sampleBuffer),
                                        decodeTimeStamp: .invalid)
        var processed: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: output, formatDescription: format,
                                                       sampleTiming: &timing, sampleBufferOut: &processed) == noErr else { return nil }
        return processed
    }
}
