import CoreGraphics
import Testing
@testable import Freyja

/// Toma según la proporción, recorte del sensor y líneas de la cuadrícula.
@Suite("Toma y cuadrícula", .tags(.designTokens))
struct CaptureFrameGeometryTests {
    @Test func defaultRatioIsTheGapOfTheDocument() {
        let frame = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.film35.longToShort)
        #expect(abs(frame.minY - 210) < 1e-9 && abs(frame.height - 960) < 1e-9 && frame.width == 720)
    }

    @Test(arguments: AspectRatioOption.allCases)
    func everyFrameKeepsItsRatioAndFitsTheCanvas(option: AspectRatioOption) {
        let frame = CaptureFrameGeometry.frame(longToShort: option.longToShort)
        let canvas = CGRect(origin: .zero, size: CameraStyleSheet.canvasSize)
        #expect(abs(frame.height / frame.width - option.longToShort) < 1e-9)
        #expect(canvas.insetBy(dx: -1e-9, dy: -1e-9).contains(frame))
    }

    @Test func ratiosTallerThanThePhoneGetSideBars() {
        let frame = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.cinerama.longToShort)
        #expect(frame.height == CameraStyleSheet.canvasSize.height)
        #expect(frame.minX > 0 && abs(frame.midX - 360) < 1e-9)
    }

    @Test func cropFollowsTheLongSideOfTheImage() {
        let portrait = CaptureFrameGeometry.centeredCrop(of: CGRect(x: 0, y: 0, width: 1080, height: 1920), longToShort: 4.0 / 3.0)
        #expect(portrait == CGRect(x: 0, y: 240, width: 1080, height: 1440))
        let landscape = CaptureFrameGeometry.centeredCrop(of: CGRect(x: 0, y: 0, width: 4032, height: 3024), longToShort: 16.0 / 9.0)
        #expect(abs(landscape.height - 2268) < 1e-9 && landscape.width == 4032)
    }

    @Test func barsSlideWithoutScalingAcrossThePhoneRatio() {
        let canvas = CameraStyleSheet.canvasSize
        let tall = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.digital.longToShort)
        let wide = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.cinerama.longToShort)
        for step in 0...20 {
            let frame = CaptureFrameGeometry.transition(from: tall, to: wide, fraction: Double(step) / 20)
            // En cada instante solo hay barras arriba y abajo o solo a los lados: nunca una toma escalada en diagonal
            #expect(abs(frame.width - canvas.width) < 1e-6 || abs(frame.height - canvas.height) < 1e-6, "paso \(step): \(frame)")
        }
        let early = CaptureFrameGeometry.transition(from: tall, to: wide, fraction: 0.1)
        #expect(early.width == canvas.width && early.height > tall.height, "primero se retiran las barras de arriba y abajo")
        let late = CaptureFrameGeometry.transition(from: tall, to: wide, fraction: 0.9)
        #expect(late.height == canvas.height && late.width < canvas.width, "después entran las de los lados")
        #expect(CaptureFrameGeometry.transition(from: tall, to: wide, fraction: 1) == wide)
    }

    @Test func barsOnTheSameSideJustSlide() {
        let start = CaptureFrameGeometry.documentFrame
        let end = CaptureFrameGeometry.frame(longToShort: AspectRatioOption.digital.longToShort)
        let halfway = CaptureFrameGeometry.transition(from: start, to: end, fraction: 0.5)
        #expect(halfway.width == start.width && abs(halfway.height - (start.height + end.height) / 2) < 1e-9)
    }

    @Test func gridsHaveTheirLineCounts() {
        let frame = CGRect(x: 0, y: 0, width: 720, height: 960)
        #expect(GridGeometry.lines(for: .none, in: frame).isEmpty)
        #expect(GridGeometry.lines(for: .thirds, in: frame).count == 4)
        #expect(GridGeometry.lines(for: .fifths, in: frame).count == 8)
        let golden = GridGeometry.lines(for: .golden, in: frame)
        #expect(golden.count == 8)
        for line in golden {
            #expect(frame.insetBy(dx: -1e-6, dy: -1e-6).contains(line.start) && frame.insetBy(dx: -1e-6, dy: -1e-6).contains(line.end))
        }
    }

    @Test func goldenGuideIsCentered() {
        let frame = CGRect(x: 0, y: 0, width: 720, height: 960)
        let verticals = GridGeometry.lines(for: .golden, in: frame).filter { $0.start.x == $0.end.x }.map(\.start.x)
        #expect(verticals.count == 2)
        #expect(abs((verticals[0] + verticals[1]) / 2 - 360) < 1e-9)
        #expect(abs(abs(verticals[1] - verticals[0]) - 720 / ((1 + 5.0.squareRoot()) / 2)) < 1e-9)
    }
}
