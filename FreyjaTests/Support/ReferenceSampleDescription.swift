import CoreGraphics
import Testing
@testable import Freyja

/// Nombre legible de cada punto de muestra en el informe de pruebas con argumentos.
extension ReferenceSample: CustomTestStringConvertible {
    var testDescription: String { "(\(point.x), \(point.y))" }
}
