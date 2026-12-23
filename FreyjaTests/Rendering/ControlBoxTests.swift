import CoreImage
import Metal
import Testing
@testable import Freyja

/// Calcular los controles de cristal, sus iconos, el obturador y la rueda del zoom dentro de su caja (`blendsControlsInBoxes`) da el mismo
/// fotograma que fusionarlos en la pantalla entera, también a la escala de un iPhone, donde las cajas no caen en píxeles
/// enteros, y con los controles pulsados, encendidos o girados.
@MainActor
@Suite("Mezclas por cajas")
struct ControlBoxTests {
    /// Redondeo de guardar cada caja en medio flotante, como el de la fusión de iconos.
    static let roundingTolerance255 = 0.05

    private func states() -> [(String, CameraSceneState)] {
        let (model, clock) = makeInteractionModel()
        let resting = model.sceneState(at: clock.now)
        var pressed = resting
        // Valores intermedios: las cajas caen en fracciones de píxel
        for control in CameraControl.allCases { pressed.pressAmounts[control] = 0.37 }
        model.topBarButtonReleased(.flash)
        model.topBarButtonReleased(.livePhoto)
        clock.now += 1
        var rotated = model.sceneState(at: clock.now)
        rotated.iconRotationDegrees = -37
        var zoomWheel = CameraSceneState.designReference
        zoomWheel.zoomDial = ZoomDialState(zoom: 1.7, layout: .fallback)
        var enteringWheel = zoomWheel
        enteringWheel.dialPresentation = 0.63
        enteringWheel.dialOpacity = 0.8
        return [("documento", .designReference), ("reposo", resting), ("pulsados", pressed), ("encendidos y girados", rotated),
                ("rueda del zoom", zoomWheel), ("rueda entrando", enteringWheel)]
    }

    @Test(arguments: [2.0, 1179.0 / 720]) func boxesGiveTheSameFrame(pixelsPerPoint: Double) throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let space = DesignSpace(pixelsPerPoint: pixelsPerPoint, canvasSize: CameraStyleSheet.canvasSize)
        let background = try DocumentContent.backgroundPlaced(for: space)
        let galleryPhoto = try DocumentContent.galleryPhoto()
        var inBoxes = RenderOptimizations.none
        inBoxes.blendsControlsInBoxes = true
        let reference = CameraCompositeRenderer(device: device)
        let boxed = CameraCompositeRenderer(device: device, optimizations: inBoxes)
        for (name, state) in states() {
            let bitmaps = [reference, boxed].map { renderer in
                SRGBBitmap(image: renderer.compose(backgroundPlacedOnCanvas: background, space: space, state: state, galleryPhoto: galleryPhoto),
                           extent: space.pixelExtent, context: renderer.context)
            }
            let whole = CGRect(origin: .zero, size: CGSize(width: bitmaps[0].width, height: bitmaps[0].height))
            let rms = bitmaps[1].rootMeanSquareError255(against: bitmaps[0], in: whole)
            // La caja de cada control por separado: un error pequeño no se diluye en la pantalla entera
            let worstControl = CameraControl.allCases.map { control in
                let frame = control.visualFrame.insetBy(dx: -30, dy: -30)
                let box = CGRect(x: frame.minX * space.pixelsPerPoint, y: frame.minY * space.pixelsPerPoint,
                                 width: frame.width * space.pixelsPerPoint, height: frame.height * space.pixelsPerPoint)
                return bitmaps[1].rootMeanSquareError255(against: bitmaps[0], in: box.integral.intersection(whole))
            }.max() ?? 0
            print("Mezclas por cajas · \(name) a \(pixelsPerPoint)×: total \(rms), peor control \(worstControl)")
            #expect(rms <= Self.roundingTolerance255, "\(name): \(rms)/255")
        }
    }

    @Test func onlyIconsOverASingleControlGoInItsBox() {
        let square = { (x: CGFloat) in CGRect(x: x, y: 0, width: 10, height: 10) }
        let controls = [square(0), square(12)]
        // Sobre el primer control; entre los dos; sin control; dos iconos que se tocan sobre el segundo
        #expect(CameraCompositeRenderer.iconsByControl(iconExtents: [square(-5)], controlExtents: controls) == [0: [0]])
        #expect(CameraCompositeRenderer.iconsByControl(iconExtents: [square(6)], controlExtents: controls).isEmpty)
        #expect(CameraCompositeRenderer.iconsByControl(iconExtents: [square(100)], controlExtents: controls).isEmpty)
        #expect(CameraCompositeRenderer.iconsByControl(iconExtents: [square(13), square(18)], controlExtents: controls).isEmpty)
    }
}
