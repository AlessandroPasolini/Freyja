import Foundation
import os

/// Intervalos de Points of Interest para Instruments: se ven junto a Time Profiler y Metal System Trace (ver PERFILADO.md).
/// Sin Instruments grabando, cada intervalo cuesta unos pocos nanosegundos.
nonisolated enum RenderSignposts {
    static let signposter = OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "Freyja", category: .pointsOfInterest)

    /// Mide `work` como un intervalo con `name`.
    static func interval<Result>(_ name: StaticString, _ work: () throws -> Result) rethrows -> Result {
        try signposter.withIntervalSignpost(name, around: work)
    }

    /// Para intervalos que abarcan varias salidas de una función: `let state = begin(...)` y `defer { end(..., state) }`.
    static func begin(_ name: StaticString) -> OSSignpostIntervalState {
        signposter.beginInterval(name)
    }

    static func end(_ name: StaticString, _ state: OSSignpostIntervalState) {
        signposter.endInterval(name, state)
    }
}
