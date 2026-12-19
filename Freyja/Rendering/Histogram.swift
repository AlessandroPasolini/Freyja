import CoreImage
import Foundation
import Metal

/// Histograma de la vista previa (diseño v2, paneles contextuales): rojo, verde, azul y luminancia en el mismo gráfico.
/// Cada canal va normalizado a [0, 1] respecto al cubo más alto de los cuatro, para que se lean juntos. Se mide sobre la
/// señal de monitorización, en sRGB codificado: es lo que se ve, no el original.
nonisolated struct Histogram: Sendable, Equatable {
    /// Cubos por canal: pocos y anchos, como las barras gruesas de la referencia del autor.
    static let binCount = 32

    var red: [Double]
    var green: [Double]
    var blue: [Double]
    var luminance: [Double]

    static let empty = Histogram(red: Array(repeating: 0, count: binCount), green: Array(repeating: 0, count: binCount),
                                 blue: Array(repeating: 0, count: binCount), luminance: Array(repeating: 0, count: binCount))

    /// Cuenta los píxeles de un mapa RGBA de 8 bits por canal. La luminancia usa los pesos Rec. 709 sobre los valores
    /// codificados, como un monitor de forma de onda (luma, no luminancia lineal).
    static func compute(rgba bytes: [UInt8], pixelCount: Int) -> Histogram {
        var red = [Double](repeating: 0, count: binCount)
        var green = red, blue = red, luminance = red
        let pixels = min(pixelCount, bytes.count / 4)
        guard pixels > 0 else { return .empty }
        let bin = { (value: Double) in min(Int(value * Double(binCount) / 256), binCount - 1) }
        for index in 0..<pixels {
            let r = Double(bytes[index * 4]), g = Double(bytes[index * 4 + 1]), b = Double(bytes[index * 4 + 2])
            red[bin(r)] += 1
            green[bin(g)] += 1
            blue[bin(b)] += 1
            luminance[bin(0.2126 * r + 0.7152 * g + 0.0722 * b)] += 1
        }
        let peak = max(red.max() ?? 0, green.max() ?? 0, blue.max() ?? 0, luminance.max() ?? 0, 1)
        let normalize = { (counts: [Double]) in counts.map { $0 / peak } }
        return Histogram(red: normalize(red), green: normalize(green), blue: normalize(blue), luminance: normalize(luminance))
    }
}

/// Mide el histograma de la imagen de fondo unas pocas veces por segundo, sobre una copia pequeña: basta para un gráfico
/// de 32 barras y no carga el dibujo de cada fotograma. La copia se codifica en su propio command buffer y el histograma se
/// calcula cuando la GPU la termina: quien la pide no espera.
// @unchecked: `lastSample` solo lo usa el hilo que llama a `sample`; `isSampling` va con `lock`.
nonisolated final class HistogramSampler: @unchecked Sendable {
    /// Lado mayor de la copia que se mide, en píxeles.
    private static let sampleLongSide: CGFloat = 96
    private static let interval: TimeInterval = 0.1

    private let context: CIContext
    private let commandQueue: MTLCommandQueue
    private var lastSample: TimeInterval = -.infinity
    private let lock = NSLock()
    private var isSampling = false

    init(context: CIContext, commandQueue: MTLCommandQueue) {
        self.context = context
        self.commandQueue = commandQueue
    }

    /// Si ha pasado el intervalo y no hay otra medida en curso, encarga una y llama a `completion` con el histograma
    /// desde la cola de Metal. `region` es la zona de la toma, en píxeles del lienzo: las bandas negras de fuera no cuentan.
    func sample(_ image: CIImage, region: CGRect, at time: TimeInterval, completion: @escaping @Sendable (Histogram) -> Void) {
        guard time - lastSample >= Self.interval, !region.isEmpty else { return }
        let canStart = lock.withLock {
            guard !isSampling else { return false }
            isSampling = true
            return true
        }
        guard canStart else { return }
        lastSample = time
        let scale = Self.sampleLongSide / max(region.width, region.height)
        let width = max(Int((region.width * scale).rounded()), 1)
        let height = max(Int((region.height * scale).rounded()), 1)
        let small = image.cropped(to: region)
            .transformed(by: CGAffineTransform(translationX: -region.minX, y: -region.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.shaderWrite, .shaderRead]
        descriptor.storageMode = .shared
        guard let texture = commandQueue.device.makeTexture(descriptor: descriptor),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            lock.withLock { isSampling = false }
            return
        }
        commandBuffer.label = "Freyja histograma"
        let signpostState = RenderSignposts.begin("Histograma")
        let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: commandBuffer)
        // Los mismos valores que antes daba el render a un bitmap RGBA8 en sRGB
        destination.colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
        _ = try? context.startTask(toRender: small, from: CGRect(x: 0, y: 0, width: width, height: height), to: destination, at: .zero)
        // unsafe: tras completarse el command buffer nadie más usa la textura
        nonisolated(unsafe) let readback = texture
        commandBuffer.addCompletedHandler { [self] _ in
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            readback.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            let histogram = Histogram.compute(rgba: bytes, pixelCount: width * height)
            lock.withLock { isSampling = false }
            RenderSignposts.end("Histograma", signpostState)
            completion(histogram)
        }
        commandBuffer.commit()
    }
}
