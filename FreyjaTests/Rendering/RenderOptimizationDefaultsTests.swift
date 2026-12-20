import Foundation
import Testing
@testable import Freyja

/// La app enciende por omisión las optimizaciones que pasaron el banco, y cada una se puede apagar con su clave.
@Suite("Interruptores de optimización")
struct RenderOptimizationDefaultsTests {
    private func emptyDefaults() throws -> UserDefaults {
        let name = "prueba.optimizaciones.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func withoutKeysTheAppUsesItsDefaults() throws {
        #expect(RenderOptimizations.fromDefaults(try emptyDefaults()) == .appDefault)
    }

    @Test func eachSwitchCanBeTurnedOffAndOn() throws {
        for entry in RenderOptimizations.switches {
            let defaults = try emptyDefaults()
            defaults.set(false, forKey: entry.key)
            #expect(RenderOptimizations.fromDefaults(defaults)[keyPath: entry.keyPath] == false, "\(entry.key) NO")
            defaults.set(true, forKey: entry.key)
            #expect(RenderOptimizations.fromDefaults(defaults)[keyPath: entry.keyPath] == true, "\(entry.key) YES")
        }
    }
}
