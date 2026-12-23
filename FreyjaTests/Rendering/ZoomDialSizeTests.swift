import CoreImage
import Metal
import Testing
@testable import Freyja

/// La rueda del zoom mide y está donde el diseño v2 (MainZoom) en cualquier pantalla: todo se escala con `DesignSpace`, así
/// que sus marcas y textos guardan el mismo tamaño y sitio en puntos de diseño y la misma proporción con el resto.
@MainActor
@Suite("Tamaño de la escala del zoom", .tags(.fidelity))
struct ZoomDialSizeTests {
    /// Píxeles de ancho del lienzo y escala de la pantalla: iPhone 16 (1179 px a 3×), iPhone 16 Pro Max (1320 px a 3×) y
    /// el render a 2× de las pruebas de fidelidad.
    @Test(arguments: [(1179.0, 3.0), (1320.0, 3.0), (1440.0, 2.0)])
    func ticksAndReadoutKeepTheirDesignSize(canvasPixelWidth: Double, screenScale: Double) throws {
        let space = DesignSpace(pixelsPerPoint: canvasPixelWidth / CameraStyleSheet.canvasSize.width, canvasSize: CameraStyleSheet.canvasSize)
        var state = CameraSceneState.designReference
        state.zoomDial = ZoomDialState(zoom: 1, layout: .fallback)
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = CameraCompositeRenderer(device: device)
        let black = CIImage(color: .black).cropped(to: space.pixelExtent)
        let image = renderer.compose(backgroundPlacedOnCanvas: black, space: space, state: state)
        let bitmap = SRGBBitmap(image: image, extent: space.pixelExtent, context: renderer.context)

        // Amarillo de la lectura y de la marca del centro, sin el halo tenue
        func isYellow(_ x: Int, _ y: Int) -> Bool {
            let offset = (y * bitmap.width + x) * 4
            let (red, green, blue) = (Int(bitmap.bytes[offset]), Int(bitmap.bytes[offset + 1]), Int(bitmap.bytes[offset + 2]))
            return red > 150 && green > 110 && blue < 90
        }
        let scale = space.pixelsPerPoint
        guard case .stroke(let strokeWidth, _) = CameraShapes[.lensTickCenter].kind else { Issue.record("la marca es un trazo"); return }
        let tick = DesignV2StyleSheet.Zoom.centerTick.frame

        // Marca del centro: en el sitio del documento, con su largo más los dos remates redondos
        let column = Int(tick.midX * scale)
        let tickRows = (Int(tick.minY * scale) - 10..<Int(tick.maxY * scale) + 10).filter { isYellow(column, $0) }
        let tickLength = CGFloat(tickRows.count) / scale
        #expect(abs(tickLength - (tick.height + strokeWidth)) < 2.5 / scale + 0.5,
                "marca: \(tickLength) pt de diseño = \(tickLength * scale / screenScale) pt en pantalla")
        let tickTop = CGFloat(tickRows.min() ?? 0) / scale + strokeWidth / 2
        #expect(abs(tickTop - tick.minY) < 1.5, "extremo de la marca: \(tickTop) pt de diseño")

        // Lectura «1×»: su altura de mayúscula es el ancho de las filas amarillas dentro de la caja del documento
        let label = DesignV2StyleSheet.Zoom.currentFactorLabel.frame
        let rows = Int(label.minY * scale)..<Int(label.maxY * scale)
        let window = Int((tick.midX - 30) * scale)..<Int((tick.midX + 30) * scale)
        let columns = window.filter { x in rows.contains { isYellow(x, $0) } }
        let capHeight = CGFloat((columns.max() ?? 0) - (columns.min() ?? 0) + 1) / scale
        #expect(abs(capHeight - ZoomDialMetrics.factorCapHeight) < 2.5 / scale + 1,
                "factor: \(capHeight) pt de diseño = \(capHeight * scale / screenScale) pt en pantalla")
        let readoutTop = CGFloat(rows.first { row in window.contains { isYellow($0, row) } } ?? 0) / scale
        #expect(abs(readoutTop - label.minY) < 2, "principio del factor: \(readoutTop) pt de diseño")
    }
}
