import Testing
@testable import Freyja

/// Curvas de Bézier cúbicas de `CameraMotionTokens`.
@Suite("Curvas temporales", .tags(.motion))
struct TimingCurveTests {
    @Test func endpointsAreFixed() {
        let curve = TimingCurve(CameraMotionTokens.sheetAppear)
        #expect(curve.progress(at: 0) == 0)
        #expect(abs(curve.progress(at: 1) - 1) < 1e-9)
    }

    @Test func linearCurveIsIdentity() {
        for fraction in stride(from: 0.0, through: 1.0, by: 0.125) {
            #expect(abs(TimingCurve.linear.progress(at: fraction) - fraction) < 1e-6)
        }
    }

    /// cubic-bezier(0.25, 0.1, 0.25, 1) es el «ease» de CSS: a mitad de tiempo va por el 80,2 %.
    @Test func cssEaseMatchesKnownValue() {
        let ease = TimingCurve(x1: 0.25, y1: 0.1, x2: 0.25, y2: 1)
        #expect(abs(ease.progress(at: 0.5) - 0.8024) < 1e-3)
    }

    @Test func releaseCurveOvershoots() {
        let curve = TimingCurve(CameraMotionTokens.pressOut)
        let peak = stride(from: 0.0, through: 1.0, by: 0.01).map(curve.progress(at:)).max() ?? 0
        #expect(peak > 1)
    }
}
