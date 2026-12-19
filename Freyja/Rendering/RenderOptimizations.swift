import Foundation

/// Interruptores de las optimizaciones de la fase 2 del perfilado (PERFILADO.md). Todos vienen apagados: con ellos apagados
/// el render es exactamente el de siempre. Se encienden para medir, con argumentos de lanzamiento del esquema
/// (`-FreyjaShutterInputCrop YES`) o con `defaults write` en el simulador; el banco de pruebas
/// (`RenderOptimizationBench`) compara cada uno con la referencia de Pixelmator y con el render sin ellos.
nonisolated struct RenderOptimizations: Sendable, Equatable, CustomStringConvertible {
    /// Componer solo cuando cambia algo: un fotograma nuevo de la cámara, el estado de escena o la foto de la galería, o
    /// mientras quede algún horneado por terminar. Sin cambios se salta el fotograma y la pantalla conserva el anterior.
    var rendersOnlyOnChange = false
    /// Una sola pirámide de desenfoque a resolución reducida para el cristal, la luz de la cúpula y los efectos del
    /// obturador. **Sin implementar**: el interruptor existe para el banco y aún no cambia nada.
    var sharesBlurPyramid = false
    /// Recortar la entrada de los efectos del obturador (brillo y desenfoque variable) a su zona más el alcance del
    /// desenfoque, en lugar de pasarles la pantalla entera.
    var cropsShutterEffectInput = false
    /// Hornear juntas las capas normales consecutivas de cada control de cristal. **Sin implementar**, como la pirámide.
    var mergesNormalLayers = false
    /// Intermedios de 8 bits (RGBA8) en el contexto del vídeo en vivo en lugar de medio flotante (RGBAh). No es exacto:
    /// pierde precisión en los desenfoques y las mezclas encadenadas.
    var usesReducedIntermediates = false

    static let none = RenderOptimizations()

    /// Cada interruptor con su clave de `UserDefaults` (y de argumento de lanzamiento), en el orden del banco.
    static let switches: [(key: String, keyPath: WritableKeyPath<RenderOptimizations, Bool>)] = [
        ("FreyjaRenderOnlyOnChange", \.rendersOnlyOnChange),
        ("FreyjaSharedBlurPyramid", \.sharesBlurPyramid),
        ("FreyjaShutterInputCrop", \.cropsShutterEffectInput),
        ("FreyjaMergeNormalLayers", \.mergesNormalLayers),
        ("FreyjaReducedIntermediates", \.usesReducedIntermediates),
    ]

    /// `UserDefaults` incluye los argumentos de lanzamiento `-Clave valor`.
    static func fromDefaults(_ defaults: UserDefaults = .standard) -> RenderOptimizations {
        var options = RenderOptimizations()
        for (key, keyPath) in switches { options[keyPath: keyPath] = defaults.bool(forKey: key) }
        return options
    }

    /// Solo el interruptor de `key` encendido.
    static func only(_ key: String) -> RenderOptimizations {
        var options = RenderOptimizations()
        if let keyPath = switches.first(where: { $0.key == key })?.keyPath { options[keyPath: keyPath] = true }
        return options
    }

    var description: String {
        let on = Self.switches.filter { self[keyPath: $0.keyPath] }.map(\.key)
        return on.isEmpty ? "ninguna" : on.joined(separator: ", ")
    }
}
