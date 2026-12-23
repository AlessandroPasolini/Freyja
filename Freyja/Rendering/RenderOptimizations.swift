import Foundation

/// Interruptores de las optimizaciones de la fase 2 del perfilado (PERFILADO.md). En la app, los que han pasado el banco
/// vienen encendidos (`appDefault`); los demás, apagados. Cada uno se cambia con un argumento de lanzamiento del esquema
/// (`-FreyjaShutterInputCrop NO`) o con `defaults write` en el simulador. Las pruebas de fidelidad usan `none`, el render
/// de referencia; el banco de pruebas (`RenderOptimizationBench`) compara cada interruptor con Pixelmator y con `none`.
nonisolated struct RenderOptimizations: Sendable, Equatable, CustomStringConvertible {
    /// Componer solo cuando cambia algo: un fotograma nuevo de la cámara, el estado de escena o la foto de la galería, o
    /// mientras quede algún horneado por terminar. Sin cambios se salta el fotograma y la pantalla conserva el anterior.
    var rendersOnlyOnChange = false
    /// Una sola pirámide de desenfoque a resolución reducida para el cristal, la luz de la cúpula y los efectos del
    /// obturador. **Sin implementar, a propósito**: en la traza del iPhone 16 todos los desenfoques juntos son menos del
    /// 0,5 % del tiempo de GPU (PERFILADO.md). El interruptor queda para el banco y no cambia nada.
    var sharesBlurPyramid = false
    /// Recortar la entrada de los efectos del obturador (brillo y desenfoque variable) a su zona más el alcance del
    /// desenfoque, en lugar de pasarles la pantalla entera.
    var cropsShutterEffectInput = false
    /// Hornear juntas las capas normales consecutivas (los iconos, que se componen con source-over) mientras están quietas,
    /// para leer una textura por fila en lugar de una por icono. Exacta salvo el redondeo del horneado: source-over es
    /// asociativo. Las mezclas que no lo son (overlay, trama, luminosidad de los controles de cristal) no se fusionan.
    var mergesNormalLayers = false
    /// Caché de intermedios en el contexto del vídeo en vivo. La traza muestra que, con la cámara a 30 fps y la pantalla a
    /// 60, los fotogramas sin imagen nueva reutilizan los intermedios y cuestan 3,5 ms de GPU en lugar de 15,6.
    var cachesLiveIntermediates = false
    /// Intermedios de 8 bits (RGBA8) en el contexto del vídeo en vivo en lugar de medio flotante (RGBAh). No es exacto:
    /// pierde precisión en los desenfoques y las mezclas encadenadas.
    var usesReducedIntermediates = false
    /// Calcular las mezclas de cada control de cristal (con su icono), del obturador, de la rueda del zoom y de la hoja de
    /// ajustes solo dentro de su caja, en un intermedio propio, en lugar de fusionarlas en un kernel que recorre la pantalla entera leyendo todas las capas.
    /// Exacta salvo el redondeo de guardar la caja en el formato de los intermedios.
    var blendsControlsInBoxes = false

    static let none = RenderOptimizations()

    /// Lo que usa la app si no se dice otra cosa: las que han quedado dentro de los límites de fidelidad (PERFILADO.md).
    static let appDefault = RenderOptimizations(rendersOnlyOnChange: true, cropsShutterEffectInput: true, mergesNormalLayers: true,
                                                cachesLiveIntermediates: true, usesReducedIntermediates: true,
                                                blendsControlsInBoxes: true)

    /// Cada interruptor con su clave de `UserDefaults` (y de argumento de lanzamiento), en el orden del banco.
    static let switches: [(key: String, keyPath: WritableKeyPath<RenderOptimizations, Bool>)] = [
        ("FreyjaRenderOnlyOnChange", \.rendersOnlyOnChange),
        ("FreyjaSharedBlurPyramid", \.sharesBlurPyramid),
        ("FreyjaShutterInputCrop", \.cropsShutterEffectInput),
        ("FreyjaMergeNormalLayers", \.mergesNormalLayers),
        ("FreyjaReducedIntermediates", \.usesReducedIntermediates),
        ("FreyjaLiveIntermediateCache", \.cachesLiveIntermediates),
        ("FreyjaControlBoxes", \.blendsControlsInBoxes),
    ]

    /// `UserDefaults` incluye los argumentos de lanzamiento `-Clave valor`; una clave que no está deja el valor de `base`.
    static func fromDefaults(_ defaults: UserDefaults = .standard, base: RenderOptimizations = .appDefault) -> RenderOptimizations {
        var options = base
        for (key, keyPath) in switches where defaults.object(forKey: key) != nil {
            options[keyPath: keyPath] = defaults.bool(forKey: key)
        }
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
