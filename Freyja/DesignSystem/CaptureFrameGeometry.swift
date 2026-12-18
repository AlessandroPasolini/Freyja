import CoreGraphics
import Foundation

/// Dónde cae la toma en el lienzo según su proporción y cómo se recorta la imagen del sensor para llenarla.
nonisolated enum CaptureFrameGeometry {
    /// El hueco entre las dos barras del documento: 720 × 960 pt, la toma 4:3 en vertical.
    static let documentFrame = CGRect(x: 0, y: CameraShapes[.frostedBarTop].bounds.maxY,
                                      width: CameraStyleSheet.canvasSize.width,
                                      height: CameraShapes[.frostedBarBottom].bounds.minY - CameraShapes[.frostedBarTop].bounds.maxY)

    /// Toma de proporción `longToShort` (alto entre ancho, en vertical), en puntos de diseño. Ocupa el ancho del lienzo
    /// y se centra en el hueco del documento; las barras crecen o se encogen a su alrededor. Si no cabe a lo alto
    /// ocupa todo el alto y las barras pasan a los lados.
    static func frame(longToShort ratio: CGFloat, canvas: CGSize = CameraStyleSheet.canvasSize) -> CGRect {
        var width = canvas.width
        var height = width * ratio
        if height > canvas.height {
            height = canvas.height
            width = height / ratio
        }
        let top = min(max(documentFrame.midY - height / 2, 0), canvas.height - height)
        return CGRect(x: (canvas.width - width) / 2, y: top, width: width, height: height)
    }

    /// Recorte centrado de `extent` con lado largo entre lado corto igual a `ratio`. El lado largo del recorte va
    /// sobre el lado largo de la imagen: en vertical es el alto, y en una foto apaisada, el ancho.
    static func centeredCrop(of extent: CGRect, longToShort ratio: CGFloat) -> CGRect {
        let isPortrait = extent.height >= extent.width
        let long = isPortrait ? extent.height : extent.width
        let short = isPortrait ? extent.width : extent.height
        var cropLong = long
        var cropShort = long / ratio
        if cropShort > short {
            cropShort = short
            cropLong = short * ratio
        }
        let size = isPortrait ? CGSize(width: cropShort, height: cropLong) : CGSize(width: cropLong, height: cropShort)
        return CGRect(x: extent.midX - size.width / 2, y: extent.midY - size.height / 2, width: size.width, height: size.height)
    }

    /// Toma intermedia del cambio de proporción. Las barras solo se deslizan: las de arriba y abajo en vertical y las de
    /// los lados en horizontal. Si el cambio cruza la proporción del teléfono, primero se retiran unas (la toma llega a
    /// ocupar el lienzo entero) y después entran las otras, sin pasar nunca por una toma escalada en diagonal. `fraction`
    /// ya lleva la curva: se reparte entre los dos tramos según lo que recorre cada uno, así el movimiento es uno solo.
    static func transition(from start: CGRect, to end: CGRect, fraction: Double,
                           canvas: CGSize = CameraStyleSheet.canvasSize) -> CGRect {
        let full = CGRect(origin: .zero, size: canvas)
        let startHasSideBars = start.width < canvas.width - 0.001
        let endHasSideBars = end.width < canvas.width - 0.001
        let startHasVerticalBars = start.height < canvas.height - 0.001
        let endHasVerticalBars = end.height < canvas.height - 0.001
        let crossesPhoneRatio = (startHasSideBars && endHasVerticalBars) || (startHasVerticalBars && endHasSideBars)
        guard crossesPhoneRatio else { return interpolate(from: start, to: end, fraction: fraction) }
        let firstLeg = travel(from: start, to: full), secondLeg = travel(from: full, to: end)
        let total = firstLeg + secondLeg
        guard total > 0 else { return end }
        let covered = CGFloat(fraction) * total
        if covered <= firstLeg {
            return interpolate(from: start, to: full, fraction: firstLeg > 0 ? Double(covered / firstLeg) : 1)
        }
        return interpolate(from: full, to: end, fraction: secondLeg > 0 ? Double((covered - firstLeg) / secondLeg) : 1)
    }

    /// Lo que se desplazan los cuatro bordes.
    private static func travel(from start: CGRect, to end: CGRect) -> CGFloat {
        abs(start.minX - end.minX) + abs(start.maxX - end.maxX) + abs(start.minY - end.minY) + abs(start.maxY - end.maxY)
    }

    /// Interpolación lineal de los bordes.
    static func interpolate(from start: CGRect, to end: CGRect, fraction: Double) -> CGRect {
        let t = CGFloat(fraction)
        return CGRect(x: start.minX + (end.minX - start.minX) * t, y: start.minY + (end.minY - start.minY) * t,
                      width: start.width + (end.width - start.width) * t, height: start.height + (end.height - start.height) * t)
    }
}

/// Líneas de la cuadrícula de encuadre dentro de la toma.
nonisolated enum GridGeometry {
    struct Line: Equatable, Sendable {
        let start: CGPoint
        let end: CGPoint
    }

    static func lines(for mode: GridMode, in frame: CGRect) -> [Line] {
        switch mode {
        case .none: []
        case .thirds: evenLines(divisions: 3, in: frame)
        case .fifths: evenLines(divisions: 5, in: frame)
        case .golden: goldenLines(in: frame)
        }
    }

    /// `divisions` × `divisions` rectángulos iguales.
    private static func evenLines(divisions: Int, in frame: CGRect) -> [Line] {
        (1..<divisions).flatMap { index -> [Line] in
            let fraction = CGFloat(index) / CGFloat(divisions)
            let x = frame.minX + frame.width * fraction
            let y = frame.minY + frame.height * fraction
            return [Line(start: CGPoint(x: x, y: frame.minY), end: CGPoint(x: x, y: frame.maxY)),
                    Line(start: CGPoint(x: frame.minX, y: y), end: CGPoint(x: frame.maxX, y: y))]
        }
    }

    /// Guía áurea, siempre centrada: un cuadrado central de lado (lado corto)/φ cuyas aristas se prolongan hasta el borde,
    /// y dos bandas a 45° que se cruzan en el centro; cada banda corta la horizontal central a ± un cuarto de ese lado.
    private static func goldenLines(in frame: CGRect) -> [Line] {
        let phi = (1 + sqrt(5.0)) / 2
        let halfSide = min(frame.width, frame.height) / CGFloat(phi) / 2
        let center = CGPoint(x: frame.midX, y: frame.midY)
        var lines: [Line] = []
        for offset in [-halfSide, halfSide] {
            lines.append(Line(start: CGPoint(x: center.x + offset, y: frame.minY), end: CGPoint(x: center.x + offset, y: frame.maxY)))
            lines.append(Line(start: CGPoint(x: frame.minX, y: center.y + offset), end: CGPoint(x: frame.maxX, y: center.y + offset)))
        }
        for slope in [CGFloat(1), CGFloat(-1)] {
            for offset in [-halfSide / 2, halfSide / 2] {
                let through = CGPoint(x: center.x + offset, y: center.y)
                if let line = clipped(through: through, direction: CGVector(dx: 1, dy: slope), to: frame) { lines.append(line) }
            }
        }
        return lines
    }

    /// Tramo de la recta que pasa por `point` con dirección `direction` dentro de `rect` (Liang–Barsky).
    static func clipped(through point: CGPoint, direction: CGVector, to rect: CGRect) -> Line? {
        var lower = -CGFloat.infinity, upper = CGFloat.infinity
        let axes: [(component: CGFloat, origin: CGFloat, minimum: CGFloat, maximum: CGFloat)] = [
            (direction.dx, point.x, rect.minX, rect.maxX),
            (direction.dy, point.y, rect.minY, rect.maxY),
        ]
        for axis in axes {
            if abs(axis.component) < 1e-12 {
                // Paralela a este eje: o está entre sus bordes o no corta el rectángulo
                guard axis.origin >= axis.minimum, axis.origin <= axis.maximum else { return nil }
                continue
            }
            let first = (axis.minimum - axis.origin) / axis.component
            let second = (axis.maximum - axis.origin) / axis.component
            lower = max(lower, min(first, second))
            upper = min(upper, max(first, second))
        }
        guard lower < upper else { return nil }
        return Line(start: CGPoint(x: point.x + direction.dx * lower, y: point.y + direction.dy * lower),
                    end: CGPoint(x: point.x + direction.dx * upper, y: point.y + direction.dy * upper))
    }
}
