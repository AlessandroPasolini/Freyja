import CoreGraphics
import Foundation

/// Escala de render: puntos de diseño (lienzo 720 × 1560, y hacia abajo) → píxeles de Core Image (y hacia arriba).
nonisolated struct DesignSpace: Equatable, Sendable {
    let pixelsPerPoint: CGFloat
    let canvasSize: CGSize

    var pixelExtent: CGRect {
        CGRect(x: 0, y: 0, width: (canvasSize.width * pixelsPerPoint).rounded(), height: (canvasSize.height * pixelsPerPoint).rounded())
    }

    var pointsPerPixel: Float { Float(1 / pixelsPerPoint) }
    var canvasHeightPoints: Float { Float(canvasSize.height) }

    func pixelPoint(fromDesign point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * pixelsPerPoint, y: (canvasSize.height - point.y) * pixelsPerPoint)
    }

    func pixelRect(fromDesign rect: CGRect) -> CGRect {
        CGRect(x: rect.minX * pixelsPerPoint,
               y: (canvasSize.height - rect.maxY) * pixelsPerPoint,
               width: rect.width * pixelsPerPoint,
               height: rect.height * pixelsPerPoint)
    }

    func designPoint(fromPixelCenterX x: Int, pixelCenterY yUp: Int) -> CGPoint {
        CGPoint(x: (CGFloat(x) + 0.5) / pixelsPerPoint, y: canvasSize.height - (CGFloat(yUp) + 0.5) / pixelsPerPoint)
    }
}
