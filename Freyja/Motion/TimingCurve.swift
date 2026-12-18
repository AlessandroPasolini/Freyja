import Foundation

/// Duración + curva cubic-bezier de CSS: (x1, y1, x2, y2) con extremos fijos en (0,0) y (1,1).
nonisolated struct MotionCurve: Sendable {
    let duration: TimeInterval
    let x1: Double
    let y1: Double
    let x2: Double
    let y2: Double
}

/// Bézier cúbica temporal (como `cubic-bezier` de CSS o CAMediaTimingFunction): dada la fracción de tiempo x,
/// resuelve el parámetro t de la curva y devuelve el progreso y. Admite y1, y2 fuera de [0, 1] para rebotes.
nonisolated struct TimingCurve: Sendable {
    private let cx, bx, ax, cy, by, ay: Double

    init(x1: Double, y1: Double, x2: Double, y2: Double) {
        cx = 3 * x1; bx = 3 * (x2 - x1) - cx; ax = 1 - cx - bx
        cy = 3 * y1; by = 3 * (y2 - y1) - cy; ay = 1 - cy - by
    }

    init(_ motion: MotionCurve) {
        self.init(x1: motion.x1, y1: motion.y1, x2: motion.x2, y2: motion.y2)
    }

    static let linear = TimingCurve(x1: 0, y1: 0, x2: 1, y2: 1)

    func progress(at fraction: Double) -> Double {
        let x = min(max(fraction, 0), 1)
        return sampleY(solveParameter(forX: x))
    }

    private func sampleX(_ t: Double) -> Double { ((ax * t + bx) * t + cx) * t }
    private func sampleY(_ t: Double) -> Double { ((ay * t + by) * t + cy) * t }
    private func sampleDerivativeX(_ t: Double) -> Double { (3 * ax * t + 2 * bx) * t + cx }

    /// Newton converge rápido en la mayoría de curvas; la bisección cubre las de pendiente casi nula.
    private func solveParameter(forX x: Double) -> Double {
        var t = x
        for _ in 0..<8 {
            let error = sampleX(t) - x
            if abs(error) < 1e-7 { return t }
            let derivative = sampleDerivativeX(t)
            if abs(derivative) < 1e-6 { break }
            t -= error / derivative
        }
        var low = 0.0, high = 1.0
        t = x
        while low < high {
            let value = sampleX(t)
            if abs(value - x) < 1e-7 { return t }
            if x > value { low = t } else { high = t }
            if high - low < 1e-9 { break }
            t = (low + high) / 2
        }
        return t
    }
}
