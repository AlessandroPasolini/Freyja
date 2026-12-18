import Foundation
import Testing
@testable import Freyja

/// Lentes del iPhone y disposición de la escala del zoom.
@Suite("Escala del zoom")
struct ZoomDialGeometryTests {
    @Test func theFocalLengthsAreThoseOfTheIPhoneLenses() {
        #expect(LensLayout.ultraWide.focalLengthMillimeters == 13)
        #expect(LensLayout.wide.focalLengthMillimeters == 24)
        #expect(LensLayout.sensorCrop.focalLengthMillimeters == 48)
        #expect(LensLayout.telephoto(zoom: 3).focalLengthMillimeters == 77)
        #expect(LensLayout.telephoto(zoom: 4).focalLengthMillimeters == 100)
        #expect(LensLayout.telephoto(zoom: 5).focalLengthMillimeters == 120)
    }

    @Test func aPhoneWithoutUltraWideOrTelephotoStartsAtOneAndKeepsTheCrop() {
        let layout = LensLayout.make(hasUltraWide: false, telephotoZoom: nil, maximumZoom: 10)
        #expect(layout.stops == [LensLayout.wide, LensLayout.sensorCrop])
        #expect(layout.minimumZoom == 1)
        #expect(layout.maximumZoom == 10)
    }

    @Test func theTelephotoIsAlwaysReachable() {
        let layout = LensLayout.make(hasUltraWide: true, telephotoZoom: 5, maximumZoom: 3)
        #expect(layout.maximumZoom == 5)
        #expect(layout.stops.map(\.zoom) == [0.5, 1, 2, 5])
    }

    @Test func focalLengthsBetweenLensesScaleTheLowerLens() {
        let layout = LensLayout.fallback
        #expect(layout.focalLength(atZoom: 1) == 24)
        #expect(layout.focalLength(atZoom: 1.5) == 36)
        #expect(layout.focalLength(atZoom: 0.7) == 18)
        #expect(layout.focalLength(atZoom: 10) == 240)
    }

    @Test func theScaleTurnsByAFixedAngleForEachDoubling() {
        let step = CameraMotionTokens.zoomDialDegreesPerDoubling
        #expect(ZoomDialScale.angle(ofZoom: 1, currentZoom: 1) == 0)
        #expect(ZoomDialScale.angle(ofZoom: 0.5, currentZoom: 1) == step, "los zooms menores, a la izquierda")
        #expect(ZoomDialScale.angle(ofZoom: 4, currentZoom: 1) == -2 * step)
        #expect(abs(ZoomDialScale.zoom(from: 1, turnedRightBy: -step) - 2) < 1e-12)
    }

    @Test func everyLensHasALongMarkAndTheMinorMarksAreEvenlySpaced() {
        let layout = LensLayout.make(hasUltraWide: true, telephotoZoom: 3.5, maximumZoom: 10)
        let marks = ZoomDialScale.marks(for: layout)
        #expect(marks.filter { $0.kind == .lens }.map(\.zoom) == [0.5, 1, 2, 3.5])
        #expect(marks.first?.zoom == 0.5 && marks.last?.zoom == 10)
        let zooms = marks.map(\.zoom)
        #expect(zooms == zooms.sorted() && Set(zooms).count == zooms.count)
        // En la escala logarítmica ninguna marca queda pegada a otra ni demasiado lejos
        let gaps = zip(zooms, zooms.dropFirst()).map { ZoomDialScale.angle(ofZoom: $0, currentZoom: $1) }
        #expect(gaps.allSatisfy { $0 > 1 && $0 < 6 }, "\(gaps)")
    }
}
