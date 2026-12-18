import Testing
@testable import Freyja

/// Valores animados leídos en un instante.
@Suite("Valores animados", .tags(.motion))
struct AnimatedValueTests {
    @Test func retargetingStartsFromTheVisibleValue() {
        var value = AnimatedValue(0)
        value.animate(to: 1, at: 0, duration: 1, curve: .linear)
        value.animate(to: 0, at: 0.5, duration: 1, curve: .linear)
        #expect(abs(value.value(at: 0.5) - 0.5) < 1e-9)
        #expect(value.value(at: 1.5) == 0)
        #expect(value.isSettled(at: 1.5))
    }
}
