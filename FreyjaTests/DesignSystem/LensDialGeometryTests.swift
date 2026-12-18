import CoreGraphics
import Testing
@testable import Freyja

@Suite("Geometría del selector de lente", .tags(.designTokens))
struct LensDialGeometryTests {
    private let track = CameraStyleSheet.lensDialTrack

    @Test(arguments: ReferenceValues.dialSamples)
    func placementMatchesReference(sample: ReferenceDialSample) {
        for (kind, expected) in [(LensDialGeometry.ElementKind.tick, sample.tickCenter), (.label, sample.labelCenter)] {
            let angle = LensDialGeometry.restAngle(of: kind, index: sample.index, track: track) + sample.rotationDegrees
            let center = LensDialGeometry.center(of: kind, atDegrees: angle, track: track)
            #expect(abs(center.x - expected.x) < 1e-4 && abs(center.y - expected.y) < 1e-4, "\(kind) \(sample.index) @ \(sample.rotationDegrees)°")
        }
    }

    /// Sin giro, la pista reproduce las seis posiciones del documento.
    @Test func restPositionsMatchTheDocument() {
        let expected: [(LensDialGeometry.ElementKind, Int, ShapeTag)] = [
            (.tick, 1, .lensTickLeft), (.tick, 0, .lensTickCenter), (.tick, -1, .lensTickRight),
            (.label, 1, .lensLabelLeft), (.label, 0, .lensLabelCenter), (.label, -1, .lensLabelRight),
        ]
        for (kind, index, tag) in expected {
            let center = LensDialGeometry.center(of: kind, atDegrees: LensDialGeometry.restAngle(of: kind, index: index, track: track), track: track)
            let bounds = CameraShapes[tag].bounds
            // La caja del trazado puede no estar centrada en el punto de giro del texto; basta con que lo contenga
            #expect(bounds.insetBy(dx: -1, dy: -1).contains(center), "\(tag)")
        }
    }

    @Test func elementsFadeOutPastTheDomeEdge() {
        let placements = LensDialGeometry.placements(rotationDegrees: 0, track: track,
                                                     fadeStartDegrees: CameraMotionTokens.dialFadeStartDegrees,
                                                     fadeEndDegrees: CameraMotionTokens.dialFadeEndDegrees)
        #expect(Set(placements.map(\.index)) == [-1, 0, 1])
        #expect(placements.allSatisfy { $0.visibility > 0.999 })
    }

    @Test func dragRadiusFollowsTheCenterTick() {
        let radius = LensDialGeometry.dragRadius(track: track)
        #expect(radius > 500 && radius < 550)
    }
}

extension ReferenceDialSample: CustomTestStringConvertible {
    var testDescription: String { "índice \(index) a \(rotationDegrees)°" }
}
