import CoreImage
import Foundation
import UIKit

/// Cómo obtener una capa horneada que aún no está en la caché.
nonisolated enum BakeMode: Sendable {
    /// Se hornea en el momento, en el hilo que la pide (pruebas, renders sueltos).
    case immediately
    /// Se encarga a la cola y entretanto se devuelve `nil`: el render en vivo nunca espera a un horneado.
    case inBackground(DispatchQueue)
}

/// Todo lo que no depende del fondo ni del estado de interacción, horneado una vez por tamaño de render.
/// Las capas que dependen de lo que elige la app (símbolos, textos) se hornean al pedirlas, aquí o en la cola de horneado.
// @unchecked: lo inmutable se fija en `init`; las cachés solo se tocan con `lock`.
nonisolated final class PreparedScene: @unchecked Sendable {
    struct BlendedLayer {
        let image: CIImage
        let mode: BlendMode
        let opacity: CGFloat
    }

    struct GlassControl {
        let name: GlassControlName
        let owner: CameraControl
        let layers: [BlendedLayer]
    }

    struct Icon {
        let owner: CameraControl
        let token: StyledLayerToken
        let image: CIImage
        /// La misma receta en `activeIconColor`, halo incluido; solo en los iconos que se encienden.
        let activeImage: CIImage?
        /// Centro de giro en píxeles, en una esquina de píxel: así un cuarto de vuelta cae exacto en la rejilla y no emborrona.
        let pivot: CGPoint
    }

    /// Una opción de la hoja de ajustes: el círculo se funde en overlay; glifo y texto van aplanados con su halo.
    struct SettingsOption {
        let circle: BlendedLayer
        let glyph: CIImage
        let label: CIImage
        /// Recetas del documento: los símbolos y textos de la app se hornean con ellas.
        let glyphToken: StyledLayerToken
        let labelToken: StyledLayerToken
        /// Centro del círculo en puntos de diseño: centro de la escala al pulsar.
        let center: CGPoint
    }

    /// La hoja de ajustes entera, en su posición abierta; el render la desplaza en cada fotograma.
    struct SettingsSheet {
        let panelCoverage: CIImage
        let grabber: BlendedLayer
        let options: [SettingsOption]
    }

    /// Formas del selector: se mueven y se desvanecen con él, así que no entran en los mapas fijos de las barras.
    static let dialShapes: Set<ShapeTag> = [.lensDialDome, .lensDialDomeClip, .lensDialDomeLightMask]

    let space: DesignSpace
    let rasterizer: ShapeRasterizer
    let factory: LayerImageFactory
    /// Producto de (1 − cobertura) de las formas negras opacas de las barras. Receta perezosa: hornearla a tamaño de lienzo costaría decenas de MB.
    let barsOpaqueKeep: CIImage
    /// Producto de (1 − cobertura·alfa) de los recortes del cristal de las barras.
    let barsClipKeep: CIImage
    let domeClipAlpha: CGFloat
    let shutterStack: CIImage
    let shutterVeil: BlendedLayer
    let leakTint: CIImage
    let glassControls: [GlassControl]
    let icons: [Icon]
    let dialTick: CIImage
    /// Las marcas de la escala del zoom: la receta de la marca del documento al largo del diseño v2 (MainZoom), con el mismo
    /// extremo exterior. La amarilla es la marca fija del centro.
    let zoomDialTick: CIImage
    let zoomDialCenterTick: CIImage
    /// El círculo de la rueda del zoom: recorta su escala y lleva el cristal y el oscurecido de la rueda.
    let zoomWheelCoverage: CIImage
    let dialLabel: CIImage
    /// Receta de los textos del selector: la escala del zoom escribe sus textos con ella.
    let dialLabelToken: StyledLayerToken
    /// Por debajo de este borde (la barra inferior) el selector queda oculto mientras entra o sale.
    let dialVisibleRect: CGRect
    let settingsSheet: SettingsSheet

    init(space: DesignSpace, context: CIContext) {
        let sheet = CameraStyleSheet.self
        let shapeRasterizer = ShapeRasterizer(space: space)
        let layerFactory = LayerImageFactory(space: space, rasterizer: shapeRasterizer, context: context)
        let white = CIImage(color: .white).cropped(to: space.pixelExtent)

        let opaqueKeep = sheet.frostedPanels.opaqueBlackShapes.filter { !PreparedScene.dialShapes.contains($0) }.reduce(white) { accumulator, tag in
            CompositeKernels.multiplyByInverseCoverage(accumulator, coverage: shapeRasterizer.coverage(tag), scale: 1)
        }
        let clipKeep = sheet.frostedPanels.clipShapes.filter { !PreparedScene.dialShapes.contains($0.shape) }.reduce(white) { accumulator, clip in
            CompositeKernels.multiplyByInverseCoverage(accumulator, coverage: shapeRasterizer.coverage(clip.shape), scale: clip.alpha)
        }

        let shutterLayers = sheet.shutter.layers.map { token in
            CompositeKernels.scaleOpacity(layerFactory.styledLayerImage(token), by: token.opacity)
        }
        let shutterExtent = shutterLayers.reduce(CGRect.null) { $0.union($1.extent) }
        let stack = shutterLayers.dropFirst().reduce(shutterLayers[0]) { stack, layer in
            CompositeKernels.sourceOver(base: stack, layer: layer, extent: shutterExtent)
        }
        let veil = sheet.shutter.luminosityVeil
        let leak = sheet.shutter.lightLeak

        let labels = Dictionary(uniqueKeysWithValues: sheet.lensLabels.map { ($0.shape, $0) })
        guard let tickToken = labels[.lensTickCenter], let labelToken = labels[.lensLabelCenter] else {
            preconditionFailure("Faltan la marca o el texto central del selector en CameraStyleSheet.lensLabels")
        }
        let barTop = CameraShapes[.frostedBarBottom].bounds.minY * space.pixelsPerPoint
        let extent = space.pixelExtent

        self.space = space
        rasterizer = shapeRasterizer
        factory = layerFactory
        barsOpaqueKeep = opaqueKeep
        barsClipKeep = clipKeep
        domeClipAlpha = sheet.frostedPanels.clipShapes.first { $0.shape == .lensDialDomeClip }?.alpha ?? 1
        shutterStack = layerFactory.bake(stack)
        shutterVeil = BlendedLayer(image: layerFactory.bake(layerFactory.styledLayerImage(veil)), mode: veil.blend, opacity: veil.opacity)
        leakTint = FieldImage.make(pixelRect: shapeRasterizer.coverage(leak.mask).extent, space: space) { designPoint in
            let tint = leak.tint(atDesignPoint: designPoint)
            return SIMD4<Float>(Float(tint.x), Float(tint.y), Float(tint.z), 1)
        }
        glassControls = sheet.glassControls.map { control in
            GlassControl(name: control.name, owner: PreparedScene.owner(of: control.name), layers: control.layers.map { token in
                BlendedLayer(image: layerFactory.bake(layerFactory.styledLayerImage(token)), mode: token.blend, opacity: token.opacity)
            })
        }
        icons = sheet.icons.map { token in
            let owner = CameraControl.allCases.first { $0.icon == token.shape } ?? .shutter
            let bounds = CameraShapes[token.shape].bounds
            let center = space.pixelPoint(fromDesign: CGPoint(x: bounds.midX, y: bounds.midY))
            return Icon(owner: owner,
                        token: token,
                        image: layerFactory.bake(layerFactory.flattenedNormalLayer(token)),
                        activeImage: owner.isToggle ? layerFactory.bake(layerFactory.flattenedNormalLayer(PreparedScene.variant(of: token, color: CameraMotionTokens.activeIconColor))) : nil,
                        pivot: CGPoint(x: center.x.rounded(), y: center.y.rounded()))
        }
        dialTick = layerFactory.bake(layerFactory.flattenedNormalLayer(tickToken))
        zoomWheelCoverage = shapeRasterizer.coverage(of: CGPath(ellipseIn: ZoomDialMetrics.wheelFrame, transform: nil),
                                                     named: "rueda del zoom")
        let zoomTickCoverage = PreparedScene.zoomDialTickCoverage(rasterizer: shapeRasterizer)
        zoomDialTick = layerFactory.bake(layerFactory.flattenedNormalLayer(tickToken, coverage: zoomTickCoverage))
        zoomDialCenterTick = layerFactory.bake(layerFactory.flattenedNormalLayer(
            PreparedScene.variant(of: tickToken, color: CameraMotionTokens.activeIconColor), coverage: zoomTickCoverage))
        dialLabel = layerFactory.bake(layerFactory.flattenedNormalLayer(labelToken))
        dialLabelToken = labelToken
        dialVisibleRect = CGRect(x: extent.minX, y: extent.height - barTop, width: extent.width, height: barTop)
        settingsSheet = PreparedScene.makeSettingsSheet(factory: layerFactory)
    }

    private static func makeSettingsSheet(factory: LayerImageFactory) -> SettingsSheet {
        let sheet = SettingsSheetStyleSheet.self
        let blended = { (token: StyledLayerToken) in
            BlendedLayer(image: factory.bake(factory.styledLayerImage(token)), mode: token.blend, opacity: token.opacity)
        }
        return SettingsSheet(
            panelCoverage: factory.rasterizer.coverage(sheet.panel.shape),
            grabber: blended(sheet.grabber),
            options: sheet.options.map { option in
                let circle = CameraShapes[option.circle.shape].bounds
                return SettingsOption(circle: blended(option.circle),
                                      glyph: factory.bake(factory.flattenedNormalLayer(option.glyph)),
                                      label: factory.bake(factory.flattenedNormalLayer(option.label)),
                                      glyphToken: option.glyph,
                                      labelToken: option.label,
                                      center: CGPoint(x: circle.midX, y: circle.midY))
            })
    }

    /// La marca central del documento (trazo y remate redondo) alargada hacia dentro hasta `ZoomDialMetrics.tickLength`.
    private static func zoomDialTickCoverage(rasterizer: ShapeRasterizer) -> CIImage {
        let token = CameraShapes[.lensTickCenter]
        guard case .stroke(let lineWidth, let lineCap) = token.kind else { preconditionFailure("La marca del selector es un trazo") }
        let line = CGMutablePath()
        line.move(to: CGPoint(x: token.bounds.midX, y: token.bounds.minY))
        line.addLine(to: CGPoint(x: token.bounds.midX, y: token.bounds.minY + ZoomDialMetrics.tickLength))
        return rasterizer.coverage(of: line.copy(strokingWithWidth: lineWidth, lineCap: lineCap, lineJoin: .round, miterLimit: 10),
                                   named: "marca de la escala del zoom")
    }

    /// Relleno y halo en el color de encendido; la opacidad y el desenfoque del halo no cambian.
    private static func variant(of token: StyledLayerToken, color: RGBA) -> StyledLayerToken {
        StyledLayerToken(shape: token.shape, color: color, blend: token.blend, opacity: token.opacity, effects: token.effects,
                                shadows: token.shadows.map { ShadowToken(color: color, opacity: $0.opacity, sigma: $0.sigma) })
    }

    // MARK: - Horneados a demanda

    private let lock = NSLock()
    /// Capas horneadas (`CIImage`) y textos de la escala (`ZoomDialText`), por clave.
    private var bakedImages: [String: Any] = [:]
    private var pendingBakes: Set<String> = []

    /// La capa de `key`, horneada con `bake` la primera vez que se pide. Con `.inBackground` devuelve `nil` hasta que la
    /// cola la termina; dos peticiones de la misma capa solo la hornean una vez.
    private func bakedImage<Value>(_ key: String, mode: BakeMode, bake: @escaping () -> Value) -> Value? {
        lock.lock()
        if let cached = bakedImages[key] as? Value {
            lock.unlock()
            return cached
        }
        switch mode {
        case .immediately:
            lock.unlock()
            let image = bake()
            lock.withLock { bakedImages[key] = image }
            return image
        case .inBackground(let queue):
            let isNew = pendingBakes.insert(key).inserted
            lock.unlock()
            if isNew {
                queue.async { [self] in
                    let image = bake()
                    lock.withLock {
                        bakedImages[key] = image
                        pendingBakes.remove(key)
                    }
                }
            }
            return nil
        }
    }

    // MARK: - Iconos de la app

    /// Un símbolo de la app con la receta del icono del documento (halo incluido), horneado la primera vez que se pide.
    /// `color` sustituye al blanco del documento en el relleno y el halo, como en los iconos encendidos.
    func appIcon(_ icon: Icon, symbol: String, color: RGBA?, mode: BakeMode = .immediately) -> CIImage? {
        let colorKey = color.map { "\($0.red),\($0.green),\($0.blue)" } ?? "document"
        let key = "icon|\(icon.token.shape.rawValue)|\(symbol)|\(colorKey)"
        return bakedImage(key, mode: mode) { [self] in
            let token = color.map { PreparedScene.variant(of: icon.token, color: $0) } ?? icon.token
            return RenderSignposts.interval("Hornear icono") {
                factory.bake(factory.flattenedNormalLayer(token, coverage: rasterizer.coverage(icon.token.shape, appSymbol: symbol)))
            }
        }
    }

    // MARK: - Opciones de la app en la hoja de ajustes

    /// El glifo de la app en el sitio del de una opción, al mismo cuerpo. Lleva la receta de los iconos de la barra superior
    /// (color y halo) y, con `highlighted`, el mismo amarillo con el halo recoloreado: todas las opciones y los iconos de
    /// arriba se ven iguales, encendidos o apagados.
    func settingsOptionGlyph(_ option: SettingsOption, glyph: SettingsOptionGlyph, highlighted: Bool,
                             mode: BakeMode = .immediately) -> CIImage? {
        let key = "glyph|\(option.glyphToken.shape.rawValue)|\(glyph)|\(highlighted)"
        return bakedImage(key, mode: mode) { [self] in
            RenderSignposts.interval("Hornear glifo de opción") {
                bakeSettingsOptionGlyph(option, glyph: glyph, highlighted: highlighted)
            }
        }
    }

    private func bakeSettingsOptionGlyph(_ option: SettingsOption, glyph: SettingsOptionGlyph, highlighted: Bool) -> CIImage {
        let shape = option.glyphToken.shape
        let coverage: CIImage
        switch glyph {
        case .symbol(let candidates):
            guard let symbol = NativeGlyphDrawing.firstAvailableSymbol(candidates) else {
                preconditionFailure("Ningún SF Symbol disponible entre \(candidates)")
            }
            coverage = rasterizer.coverage(shape, appSymbol: symbol, quarterTurnsClockwise: 0)
        case .text(let string):
            coverage = rasterizer.coverage(shape, appText: string,
                                           capHeight: CameraShapes[shape].bounds.height * CameraMotionTokens.settingsOptionTextGlyphCapHeight,
                                           weight: CameraMotionTokens.settingsOptionTextGlyphWeight,
                                           tracking: CameraMotionTokens.settingsOptionTextGlyphTracking)
        }
        let recipe = PreparedScene.settingsOptionGlyphRecipe(for: shape)
        let token = highlighted ? PreparedScene.variant(of: recipe, color: CameraMotionTokens.activeIconColor) : recipe
        return factory.bake(factory.flattenedNormalLayer(token, coverage: coverage))
    }

    /// La receta del icono de la barra superior elegido en `settingsOptionGlyphRecipeIcon`, sobre la forma del glifo de la opción.
    private static func settingsOptionGlyphRecipe(for shape: ShapeTag) -> StyledLayerToken {
        guard let icon = CameraStyleSheet.icons.first(where: { $0.shape == CameraMotionTokens.settingsOptionGlyphRecipeIcon }) else {
            preconditionFailure("Falta el icono \(CameraMotionTokens.settingsOptionGlyphRecipeIcon) en CameraStyleSheet.icons")
        }
        return StyledLayerToken(shape: shape, color: icon.color, blend: icon.blend, opacity: icon.opacity, effects: icon.effects,
                                shadows: icon.shadows)
    }

    /// Un texto de la app en el sitio del «LIVE» de una opción, a su altura de mayúscula y centrado bajo el círculo.
    func settingsOptionLabel(_ option: SettingsOption, text: String, mode: BakeMode = .immediately) -> CIImage? {
        let key = "label|\(option.labelToken.shape.rawValue)|\(text)"
        return bakedImage(key, mode: mode) { [self] in
            let coverage = rasterizer.coverage(option.labelToken.shape, appText: text, maxWidth: CameraMotionTokens.settingsOptionLabelMaxWidth)
            return factory.bake(factory.flattenedNormalLayer(option.labelToken, coverage: coverage))
        }
    }

    // MARK: - Escala del zoom

    struct ZoomDialText {
        let image: CIImage
        /// Lo que ocupa a lo largo del radio, en puntos de diseño.
        let length: CGFloat
    }

    /// Un texto de la escala con la receta de los textos del selector (blanco con su halo) o en amarillo, horneado la
    /// primera vez. Empieza en el origen de píxeles y baja a lo largo del radio. Al girar la escala la lectura cambia en
    /// casi cada fotograma: en vivo cada texto nuevo se hornea en la cola, no en el fotograma.
    func zoomDialText(_ string: String, capHeight: CGFloat, highlighted: Bool, mode: BakeMode = .immediately) -> ZoomDialText? {
        bakedImage("zoomText|\(string)|\(capHeight)|\(highlighted)", mode: mode) { [self] in
            let coverage = rasterizer.radialTextCoverage(string, capHeight: capHeight)
            let token = highlighted ? PreparedScene.variant(of: dialLabelToken, color: CameraMotionTokens.activeIconColor) : dialLabelToken
            return ZoomDialText(image: factory.bake(factory.flattenedNormalLayer(token, coverage: coverage.image)), length: coverage.length)
        }
    }

    // MARK: - Botón de grabar

    /// `RecordButton.png` (de `grabar.pxd`) centrado en el obturador, con el borde de su aro sobre el aro del obturador.
    /// Sin el recurso (no debería pasar), o mientras se hornea, el modo vídeo conserva el obturador del documento.
    func recordButton(mode: BakeMode = .immediately) -> CIImage? {
        guard let image = bakedImage("recordButton", mode: mode, bake: { [self] in makeRecordButton() ?? CIImage.empty() }),
              !image.extent.isEmpty else { return nil }
        return image
    }

    private func makeRecordButton() -> CIImage? {
        guard let cgImage = UIImage(named: "RecordButton")?.cgImage else { return nil }
        // Valores sRGB codificados tal cual, como las demás capas horneadas
        let image = CIImage(cgImage: cgImage, options: [.colorSpace: NSNull()])
        let rim = CameraShapes[.shutterRim].bounds
        let scale = rim.width / 2 * space.pixelsPerPoint / CameraMotionTokens.recordButtonRingRadiusPixels
            * CameraMotionTokens.recordButtonImagePixels / image.extent.width
        let center = space.pixelPoint(fromDesign: CGPoint(x: rim.midX, y: rim.midY))
        return factory.bake(image.transformed(by: CGAffineTransform(translationX: -image.extent.midX, y: -image.extent.midY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))))
    }

    // MARK: - Barras según la proporción

    private var frameKeepCache: (frame: CGRect, opaque: CIImage, clip: CIImage)?

    /// Máscaras del cristal esmerilado para una toma distinta de la del documento: dentro de la toma se ve la imagen;
    /// fuera, la barra (negro opaco y copia desenfocada al alfa del recorte de la barra inferior).
    func barKeeps(for designFrame: CGRect) -> (opaque: CIImage, clip: CIImage) {
        if let cache = lock.withLock({ frameKeepCache }), cache.frame == designFrame { return (cache.opaque, cache.clip) }
        let extent = space.pixelExtent
        // A píxel entero: el borde de la toma es una arista recta y no necesita antialias
        let frame = space.pixelRect(fromDesign: designFrame).integral.intersection(extent)
        let clipAlpha = CameraStyleSheet.frostedPanels.clipShapes.first { $0.shape == .frostedBarBottomClip }?.alpha ?? 0.6
        let inside = CIImage(color: .white).cropped(to: frame)
        let opaque = inside.composited(over: CIImage(color: .black).cropped(to: extent))
        let barKeep = 1 - clipAlpha
        let clip = inside.composited(over: CIImage(color: CIColor(red: barKeep, green: barKeep, blue: barKeep)).cropped(to: extent))
        lock.withLock { frameKeepCache = (designFrame, opaque, clip) }
        return (opaque, clip)
    }

    private static func owner(of glass: GlassControlName) -> CameraControl {
        guard let control = CameraControl.allCases.first(where: { $0.glassControl == glass }) else {
            preconditionFailure("Ningún CameraControl usa el cristal \(glass)")
        }
        return control
    }

    /// Miniatura de la galería lista para componer: la foto cubre el hueco sin deformarse (recorte central),
    /// con la máscara del avatar del documento. Se hornea: el renderer la guarda mientras no cambie la foto.
    func galleryThumbnail(from photo: CIImage) -> CIImage {
        let token = CameraStyleSheet.galleryThumbnail
        let target = space.pixelRect(fromDesign: token.frame)
        let source = photo.extent
        let fill = max(target.width / source.width, target.height / source.height)
        let placed = photo
            .transformed(by: CGAffineTransform(translationX: -source.midX, y: -source.midY)
                .concatenating(CGAffineTransform(scaleX: fill, y: fill))
                .concatenating(CGAffineTransform(translationX: target.midX, y: target.midY)))
            .cropped(to: target)
        let masked = CompositeKernels.applyMaskDensity(placed, coverage: rasterizer.coverage(token.mask), density: token.maskDensity)
        return factory.bake(masked)
    }
}
