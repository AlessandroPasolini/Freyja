import CoreImage
import Foundation
import Metal
import Testing
@testable import Freyja

/// Banco de la fase 2 (PERFILADO.md, «Fase 2»). Renderiza el estado del documento a 2× con cada optimización encendida
/// por separado y con todas a la vez, y para cada configuración:
/// - mide el RMS por región frente a la referencia de Pixelmator y frente al render sin optimizaciones;
/// - mide el tiempo de GPU por fotograma (`gpuEndTime − gpuStartTime` del command buffer), mediana de varias pasadas.
///
/// El umbral aceptable es el de las pruebas de fidelidad (`MainScreenFidelityTests.regions`). Imprime una tabla en el
/// registro de la prueba. En el simulador el tiempo de GPU no es representativo: sirve para comparar configuraciones
/// entre sí, no para dar cifras; las que cuentan salen en un iPhone.
@MainActor
@Suite("Banco de optimizaciones (fase 2)", .tags(.benchmark), .serialized)
struct RenderOptimizationBench {
    private static let warmUpPasses = 3
    /// Rondas en las que se mide cada configuración una vez, por turnos: la GPU sube de frecuencia mientras trabaja, y
    /// medir una configuración entera tras otra favorecía a las últimas.
    private static let rounds = 9
    /// RMS máximo frente al render actual que se acepta como redondeo de la fusión de iconos: hornear la pila en RGBAh
    /// redondea a media precisión antes de la composición final, y eso a veces mueve un nivel de 8 bits en los bordes.
    private static let mergeRoundingTolerance255 = 0.05

    private struct Measurement {
        let name: String
        let againstPixelmator: [(region: FidelityRegion, rms: Double)]
        let againstBaseline: Double
        let gpuMilliseconds: Double?
    }

    @Test func everySwitchAgainstPixelmatorAndTheCurrentRender() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let space = DesignSpace(pixelsPerPoint: 2, canvasSize: CameraStyleSheet.canvasSize)
        let background = try DocumentContent.backgroundPlaced(for: space)
        let galleryPhoto = try DocumentContent.galleryPhoto()
        let pixelmator = try Fixture.image(named: "PixelmatorReference", extension: "heic")

        var all = RenderOptimizations()
        for entry in RenderOptimizations.switches { all[keyPath: entry.keyPath] = true }
        let configurations: [(String, RenderOptimizations)] = [("ninguna", .none)]
            + RenderOptimizations.switches.map { ($0.key, RenderOptimizations.only($0.key)) }
            + [("todas", all), ("por omisión de la app", .appDefault)]

        var baseline: SRGBBitmap?
        var measurements: [Measurement] = []
        var timed: [(renderer: CameraCompositeRenderer, composite: CIImage)] = []
        for (name, optimizations) in configurations {
            let renderer = CameraCompositeRenderer(device: device, optimizations: optimizations)
            let composite = renderer.compose(backgroundPlacedOnCanvas: background, space: space, state: .designReference,
                                             galleryPhoto: galleryPhoto)
            // Con el contexto del vídeo en vivo, que es el que cambia con los intermedios reducidos
            let rendered = SRGBBitmap(image: composite, extent: space.pixelExtent, context: renderer.liveContext)
            let reference = SRGBBitmap(image: pixelmator, extent: space.pixelExtent, context: renderer.context)
            let whole = CGRect(origin: .zero, size: CGSize(width: rendered.width, height: rendered.height))
            let current = baseline ?? rendered
            if baseline == nil { baseline = rendered }
            let scale = space.pixelsPerPoint
            let regions = MainScreenFidelityTests.regions.map { region in
                let pixelRect = CGRect(x: region.designRect.minX * scale, y: region.designRect.minY * scale,
                                       width: region.designRect.width * scale, height: region.designRect.height * scale)
                return (region, rendered.rootMeanSquareError255(against: reference, in: pixelRect))
            }
            measurements.append(Measurement(name: name, againstPixelmator: regions,
                                            againstBaseline: rendered.rootMeanSquareError255(against: current, in: whole),
                                            gpuMilliseconds: nil))
            timed.append((renderer, composite))
        }
        let gpu = try Self.gpuMilliseconds(timed, device: device, space: space)
        measurements = zip(measurements, gpu).map {
            Measurement(name: $0.name, againstPixelmator: $0.againstPixelmator, againstBaseline: $0.againstBaseline, gpuMilliseconds: $1)
        }
        print(Self.table(measurements))

        for measurement in measurements {
            let optimizations = configurations.first { $0.0 == measurement.name }!.1
            // Las exactas no cambian ni un píxel; la fusión de iconos y las cajas, solo el redondeo a medio flotante
            if !optimizations.usesReducedIntermediates {
                let tolerance = (optimizations.mergesNormalLayers ? Self.mergeRoundingTolerance255 : 0)
                    + (optimizations.blendsControlsInBoxes ? ControlBoxTests.roundingTolerance255 : 0)
                #expect(measurement.againstBaseline <= tolerance,
                        "\(measurement.name) cambia el render: \(measurement.againstBaseline)/255 (tolerancia \(tolerance))")
            }
            // Todas, incluidas las aproximadas, deben quedar dentro de los límites de las pruebas de fidelidad
            for (region, rms) in measurement.againstPixelmator {
                #expect(rms <= region.limit255, "\(measurement.name) · \(region.name): \(rms)/255 (límite \(region.limit255))")
            }
        }
    }

    /// Mediana, por configuración, del tiempo de GPU de componer su imagen en una textura del tamaño del lienzo, midiendo
    /// todas por turnos; `nil` si el dispositivo no da tiempos (algunos simuladores devuelven 0).
    private static func gpuMilliseconds(_ timed: [(renderer: CameraCompositeRenderer, composite: CIImage)], device: MTLDevice,
                                        space: DesignSpace) throws -> [Double?] {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(space.pixelExtent.width),
                                                                  height: Int(space.pixelExtent.height), mipmapped: false)
        descriptor.usage = [.shaderWrite, .renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let texture = try #require(device.makeTexture(descriptor: descriptor))
        let queue = try #require(device.makeCommandQueue())
        func time(_ entry: (renderer: CameraCompositeRenderer, composite: CIImage)) throws -> Double {
            let commandBuffer = try #require(queue.makeCommandBuffer())
            let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: commandBuffer)
            _ = try entry.renderer.liveContext.startTask(toRender: entry.composite, to: destination)
            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
            return (commandBuffer.gpuEndTime - commandBuffer.gpuStartTime) * 1000
        }
        for entry in timed { for _ in 0..<warmUpPasses { _ = try time(entry) } }
        var times = Array(repeating: [Double](), count: timed.count)
        for _ in 0..<rounds {
            for (index, entry) in timed.enumerated() {
                let milliseconds = try time(entry)
                if milliseconds > 0 { times[index].append(milliseconds) }
            }
        }
        return times.map { $0.isEmpty ? nil : $0.sorted()[$0.count / 2] }
    }

    private static func table(_ measurements: [Measurement]) -> String {
        func format(_ value: Double) -> String { String(format: "%.3f", value) }
        var lines = ["", "Banco de la fase 2 · estado del documento a 2× · RMS en niveles de 8 bits"]
        lines.append(["Configuración", "GPU ms (mediana)", "RMS frente a sin optimizaciones", "Peor región frente a Pixelmator"]
            .joined(separator: " | "))
        for measurement in measurements {
            let worst = measurement.againstPixelmator.max { $0.rms - $0.region.limit255 < $1.rms - $1.region.limit255 }!
            lines.append([measurement.name, measurement.gpuMilliseconds.map(format) ?? "sin datos",
                          format(measurement.againstBaseline),
                          "\(worst.region.name) \(format(worst.rms)) (límite \(format(worst.region.limit255)))"]
                .joined(separator: " | "))
        }
        for measurement in measurements {
            lines.append("\(measurement.name): " + measurement.againstPixelmator
                .map { "\($0.region.name) \(format($0.rms))" }.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }
}
