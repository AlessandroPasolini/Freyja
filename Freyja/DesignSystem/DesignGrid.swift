import CoreGraphics
import Foundation

/// Rejilla de maquetación de los paneles: 3 × 3 celdas y cada celda dividida en 7 × 7 módulos (21 × 21 en total).
/// Solo sirve para colocar elementos al diseñar; no se dibuja ni tiene que ver con la cuadrícula de encuadre de la toma.
/// Las posiciones se dan en módulos (pueden ser fraccionarias para centrar en medio módulo) y se devuelven en puntos de diseño.
nonisolated struct DesignGrid: Equatable, Sendable {
    static let cellsPerSide = 3
    static let modulesPerCell = 7
    static let modulesPerSide = cellsPerSide * modulesPerCell

    let frame: CGRect

    var moduleWidth: CGFloat { frame.width / CGFloat(Self.modulesPerSide) }
    var moduleHeight: CGFloat { frame.height / CGFloat(Self.modulesPerSide) }

    /// Borde izquierdo del módulo `column` (0…21).
    func x(_ column: CGFloat) -> CGFloat { frame.minX + column * moduleWidth }
    /// Borde superior del módulo `row` (0…21).
    func y(_ row: CGFloat) -> CGFloat { frame.minY + row * moduleHeight }

    func point(column: CGFloat, row: CGFloat) -> CGPoint { CGPoint(x: x(column), y: y(row)) }

    /// Rectángulo que empieza en el módulo (`column`, `row`) y ocupa `columns` × `rows` módulos.
    func rect(column: CGFloat, row: CGFloat, columns: CGFloat, rows: CGFloat) -> CGRect {
        CGRect(x: x(column), y: y(row), width: columns * moduleWidth, height: rows * moduleHeight)
    }

    /// Celda (`column`, `row`) de la rejilla de 3 × 3.
    func cell(column: Int, row: Int) -> CGRect {
        let modules = CGFloat(Self.modulesPerCell)
        return rect(column: CGFloat(column) * modules, row: CGFloat(row) * modules, columns: modules, rows: modules)
    }
}
