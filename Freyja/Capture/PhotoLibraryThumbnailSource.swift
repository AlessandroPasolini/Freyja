import CoreImage
import Foundation
import ImageIO
import Photos
import UIKit

/// Imagen para la miniatura de la galería. `identifier` cambia solo cuando cambia la imagen: el render la
/// recorta y enmascara una vez por identificador, no en cada fotograma.
nonisolated struct GalleryPhoto: @unchecked Sendable {
    let identifier: String
    /// Sin colocar: el render la escala para cubrir el hueco de la miniatura.
    let image: CIImage
}

/// Lo que la vista Metal lee en cada fotograma; `nil` deja el botón de la galería solo con su cristal.
nonisolated protocol GalleryPhotoSource: AnyObject {
    var latestPhoto: GalleryPhoto? { get }
}

/// El elemento más reciente de Fotos (foto o vídeo, como la galería de la cámara del sistema), actualizado cuando
/// cambia la fototeca, por ejemplo tras hacer una foto. Con acceso limitado usa el más reciente de los elegidos.
/// El acceso de lectura se pide al arrancar, tras la cámara y el micrófono. Sin él, muestra la última foto hecha con Freyja.
/// Fotos avisa de los cambios en una cola propia: el estado se protege con `lock`.
nonisolated final class PhotoLibraryThumbnailSource: NSObject, GalleryPhotoSource, PHPhotoLibraryChangeObserver, @unchecked Sendable {
    /// Lado, en píxeles, de la imagen que se pide: el hueco mide 72 pt de diseño, unos 120 px en un iPhone a 3×.
    private static let requestedPixelSide: CGFloat = 240

    private let lock = NSLock()
    private var photo: GalleryPhoto?
    private var fetchResult: PHFetchResult<PHAsset>?
    /// Elemento y versión que muestra (o está pidiendo) la miniatura.
    private var assetKey: String?
    private var isObserving = false
    private var pendingRequest: PHImageRequestID?

    var latestPhoto: GalleryPhoto? {
        lock.lock()
        defer { lock.unlock() }
        return photo
    }

    /// Pide leer la fototeca (si ya se respondió, contesta al momento sin diálogo) y, con acceso total o limitado, empieza
    /// a seguirla. No es imprescindible: sin él la miniatura muestra solo lo que se hace con Freyja.
    func start() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            guard let self, status == .authorized || status == .limited else { return }
            lock.lock()
            let shouldRegister = !isObserving
            isObserving = true
            lock.unlock()
            if shouldRegister { PHPhotoLibrary.shared().register(self) }
            refresh()
        }
    }

    /// Foto recién hecha (ya filtrada y recortada). Sin acceso de lectura es lo único que llena la miniatura; con él,
    /// el aviso de cambio de la fototeca la sustituye por el elemento guardado.
    func showCapturedPhoto(_ data: Data) {
        let signpostState = CaptureSignposts.begin("Miniatura de la captura")
        defer { CaptureSignposts.end("Miniatura de la captura", signpostState) }
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil) else { return }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Aplica la orientación EXIF: la miniatura sale derecha como en Fotos
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.requestedPixelSide,
        ] as CFDictionary
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, thumbnailOptions) else { return }
        setPhoto(GalleryPhoto(identifier: "captura|\(UUID().uuidString)", image: CIImage(cgImage: thumbnail)))
    }

    func stop() {
        lock.lock()
        let wasObserving = isObserving
        isObserving = false
        lock.unlock()
        if wasObserving { PHPhotoLibrary.shared().unregisterChangeObserver(self) }
    }

    // MARK: - PHPhotoLibraryChangeObserver

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        lock.lock()
        let current = fetchResult
        lock.unlock()
        // Sin resultado previo, o si cambió (altas, bajas, ediciones), se vuelve a buscar el más reciente
        guard let current else { refresh(); return }
        if changeInstance.changeDetails(for: current) != nil { refresh() }
    }

    // MARK: - Privado

    private func refresh() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        options.fetchLimit = 1
        let result = PHAsset.fetchAssets(with: options)
        let asset = result.firstObject
        let key = asset.map { "\($0.localIdentifier)|\($0.modificationDate?.timeIntervalSinceReferenceDate ?? 0)" }
        lock.lock()
        fetchResult = result
        let isUnchanged = key == assetKey
        assetKey = key
        lock.unlock()
        guard !isUnchanged else { return }
        guard let asset, let key else {
            setPhoto(nil)
            return
        }
        let requestOptions = PHImageRequestOptions()
        requestOptions.deliveryMode = .opportunistic
        requestOptions.resizeMode = .fast
        requestOptions.isNetworkAccessAllowed = true
        let side = Self.requestedPixelSide
        let manager = PHImageManager.default()
        lock.lock()
        if let previous = pendingRequest { manager.cancelImageRequest(previous) }
        lock.unlock()
        let request = manager.requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFill,
                                           options: requestOptions) { [weak self] image, _ in
            // La entrega oportunista llama primero con una versión degradada y después con la buena: ambas valen
            guard let self, let image, let cgImage = image.cgImage else { return }
            let oriented = CIImage(cgImage: cgImage).oriented(CGImagePropertyOrientation(image.imageOrientation))
            setPhoto(GalleryPhoto(identifier: "\(key)|\(Int(oriented.extent.width))", image: oriented))
        }
        lock.lock()
        pendingRequest = request
        lock.unlock()
    }

    private func setPhoto(_ newPhoto: GalleryPhoto?) {
        lock.lock()
        photo = newPhoto
        lock.unlock()
    }
}

private extension CGImagePropertyOrientation {
    nonisolated init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
