import Foundation

/// Valor que interpola en el tiempo hacia un destino con una curva. Se consulta por instante (el render lo hace por fotograma),
/// así que no depende de ningún bucle propio. Cambiar de destino a mitad de animación parte del valor visible.
nonisolated struct AnimatedValue: Sendable {
    private var origin: Double
    private(set) var target: Double
    private var startTime: TimeInterval = 0
    private var duration: TimeInterval = 0
    private var curve: TimingCurve = .linear

    init(_ value: Double) {
        origin = value
        target = value
    }

    func value(at time: TimeInterval) -> Double {
        guard duration > 0 else { return target }
        let fraction = (time - startTime) / duration
        if fraction >= 1 { return target }
        return origin + (target - origin) * curve.progress(at: fraction)
    }

    func isSettled(at time: TimeInterval) -> Bool {
        duration <= 0 || time - startTime >= duration
    }

    mutating func animate(to newTarget: Double, at time: TimeInterval, duration newDuration: TimeInterval, curve newCurve: TimingCurve) {
        origin = value(at: time)
        target = newTarget
        startTime = time
        duration = newDuration
        curve = newCurve
    }

    mutating func animate(to newTarget: Double, at time: TimeInterval, motion: MotionCurve) {
        animate(to: newTarget, at: time, duration: motion.duration, curve: TimingCurve(motion))
    }

    mutating func jump(to value: Double) {
        origin = value
        target = value
        duration = 0
    }
}
