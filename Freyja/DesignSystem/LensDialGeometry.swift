import CoreGraphics
import Foundation

/// Geometría del selector de lente giratorio. Con giro 0 reproduce exactamente las posiciones del .pxd;
/// fuera de ellas extrapola la misma pista (contorno de la cúpula menos un margen que crece con sin²φ).
nonisolated enum LensDialGeometry {
    enum ElementKind: Sendable, CaseIterable {
        case tick, label
    }

    struct Placement: Sendable {
        let kind: ElementKind
        let index: Int
        /// Posición angular en la pista, grados; positivo hacia la izquierda.
        let angleDegrees: Double
        let center: CGPoint
        /// Giro propio del elemento, grados antihorarios.
        let orientationDegrees: Double
        /// 0…1: se desvanece al acercarse al borde de la cúpula.
        let visibility: Double
    }

    static func edgeRadius(atDegrees angle: Double, track: LensDialTrackToken) -> Double {
        let position = (angle - track.edgeAngleStart) / track.edgeAngleStep
        let lastIndex = track.edgeRadius.count - 1
        guard position > 0 else { return track.edgeRadius[0] }
        guard position < Double(lastIndex) else { return track.edgeRadius[lastIndex] }
        let lower = Int(position)
        let fraction = position - Double(lower)
        return track.edgeRadius[lower] * (1 - fraction) + track.edgeRadius[lower + 1] * fraction
    }

    static func center(of kind: ElementKind, atDegrees angle: Double, track: LensDialTrackToken) -> CGPoint {
        let element = elementKind(kind, in: track)
        let growth = angle > 0 ? element.insetGrowthLeft : element.insetGrowthRight
        let radians = angle * .pi / 180
        let radius = edgeRadius(atDegrees: angle, track: track) - (element.baseInset + growth * pow(sin(radians), 2))
        return CGPoint(x: Double(track.pivot.x) - radius * sin(radians), y: Double(track.pivot.y) - radius * cos(radians))
    }

    static func restAngle(of kind: ElementKind, index: Int, track: LensDialTrackToken) -> Double {
        let element = elementKind(kind, in: track)
        switch index {
        case 0: return element.restAngleCenter
        case 1: return element.restAngleLeft
        case -1: return element.restAngleRight
        default: return Double(index) * track.detentDegrees
        }
    }

    static func placements(rotationDegrees: Double, track: LensDialTrackToken,
                           fadeStartDegrees: Double, fadeEndDegrees: Double) -> [Placement] {
        var result: [Placement] = []
        for index in -track.elementRange...track.elementRange {
            for kind in ElementKind.allCases {
                let angle = restAngle(of: kind, index: index, track: track) + rotationDegrees
                let fade = 1 - Smoothstep.unit((abs(angle) - fadeStartDegrees) / (fadeEndDegrees - fadeStartDegrees))
                guard fade > 0.001 else { continue }
                result.append(Placement(kind: kind, index: index, angleDegrees: angle,
                                        center: center(of: kind, atDegrees: angle, track: track),
                                        orientationDegrees: Double(index) * track.detentDegrees + rotationDegrees,
                                        visibility: fade))
            }
        }
        return result
    }

    /// Radio de la marca central: convierte un arrastre horizontal en grados para que la pista siga al dedo.
    static func dragRadius(track: LensDialTrackToken) -> Double {
        let center = center(of: .tick, atDegrees: 0, track: track)
        return Double(track.pivot.y - center.y)
    }

    private static func elementKind(_ kind: ElementKind, in track: LensDialTrackToken) -> LensDialTrackToken.ElementKind {
        kind == .tick ? track.tick : track.label
    }
}
