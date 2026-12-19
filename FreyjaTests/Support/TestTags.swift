import Testing

/// Etiquetas para ejecutar un subconjunto de las pruebas, en el navegador de pruebas de Xcode o con un plan de pruebas.
extension Tag {
    /// Modelo de interacción con reloj manual: rápidas y sin GPU.
    @Tag static var interaction: Self
    /// Render en Metal frente al de Pixelmator: necesitan GPU y son las más lentas.
    @Tag static var fidelity: Self
    /// Tokens generados y catálogo de formas y controles frente al documento y a Python.
    @Tag static var designTokens: Self
    /// Curvas temporales y valores animados.
    @Tag static var motion: Self
    /// Banco de la fase 2: fidelidad y tiempo de GPU con cada optimización. Lento; imprime una tabla.
    @Tag static var benchmark: Self
}
