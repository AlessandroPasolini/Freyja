import Foundation
import os

/// Intervalos de Points of Interest del procesado de fotos (ver PERFILADO.md).
nonisolated enum CaptureSignposts {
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
