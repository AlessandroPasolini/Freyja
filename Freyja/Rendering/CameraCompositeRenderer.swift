import CoreImage
import Foundation
import Metal

/// Recompone el documento de Pixelmator en cada fotograma sobre cualquier fondo (cámara o foto) y aplica el estado de interacción.
/// El orden de las capas es el del documento, de abajo arriba; ver ARQUITECTURA.md («Un fotograma»).
/// Cada instancia se usa desde un solo hilo a la vez (el de render en vivo, o el de la prueba).
nonisolated final class CameraCompositeRenderer {
    /// Para los horneados de capas estáticas: guarda intermedios, que se reutilizan entre horneados.
    let context: CIContext
    /// Para los fotogramas en vivo: mismas opciones, sin caché de intermedios, que en cada fotograma son distintos y solo
    /// ocuparían memoria.
    let liveContext: CIContext
    /// `nil`: lo que falta se hornea al pedirlo (pruebas, renders sueltos). Con cola, el render en vivo no espera: la escena
    /// y las capas de la app se hornean en ella y, mientras tanto, el fotograma sale sin ese elemento (o con el anterior).
    var bakeQueue: DispatchQueue?
    /// Optimizaciones de la fase 2. Por omisión ninguna, el render de referencia; la app pasa las suyas (`RenderOptimizations`).
    let optimizations: RenderOptimizations
    /// Falso si el último fotograma salió sin algún elemento, o con el de antes, porque aún se horneaba: el siguiente
    /// fotograma debe componerse aunque nada haya cambiado.
    private(set) var lastFrameIsComplete = true
    private var preparedScene: PreparedScene?
    /// La escena que se está horneando en `bakeQueue` para ese tamaño.
    private var sceneInProgress: (space: DesignSpace, result: BakeResult<PreparedScene>)?
    private var hasPrewarmedScene = false
    /// Lo último que se dibujó de cada elemento que la app hornea a demanda: se sigue dibujando mientras su sustituto
    /// (otro símbolo, otro texto) está en el horno.
    private var lastAppIcons: [String: CIImage] = [:]
    private var lastOptionContents: [String: CIImage] = [:]
    private var lastZoomDialTexts: [String: PreparedScene.ZoomDialText] = [:]
    private var hasPrewarmedZoomDial = false
    /// Miniatura horneada de la última foto recibida, por identificador; se descarta si cambia el tamaño del lienzo.
    private var galleryThumbnailCache: (identifier: String, image: CIImage)?
    /// Fusión de los iconos (`mergesNormalLayers`): las claves del fotograma anterior, para saber qué iconos están quietos,
    /// y los grupos ya horneados por conjunto de iconos quietos, del más reciente al más antiguo.
    private var previousIconKeys: [IconLayerKey]?
    private var mergedIconBakes: [(key: [IconLayerKey], result: BakeResult<[CIImage]>)] = []
    /// Cuántas veces un icono se ha dibujado con el símbolo anterior mientras se horneaba el nuevo.
    private var iconFallbackCount = 0

    private var bakeMode: BakeMode { bakeQueue.map { .inBackground($0) } ?? .immediately }

    #if DEBUG
    /// Las cachés de reserva (`lastAppIcons`…) no llevan cerrojo porque el renderer se usa desde un solo hilo a la vez. Si
    /// dos hilos compusieran a la vez, el diccionario se corrompería en silencio y el fallo saldría mucho después, lejos
    /// de la causa: en Debug, el segundo para en el acto con su pila.
    private let composeEntry = NSLock()
    private var isComposing = false
    private func enterCompose() {
        let wasComposing = composeEntry.withLock {
            defer { isComposing = true }
            return isComposing
        }
        precondition(!wasComposing, "CameraCompositeRenderer compuesto desde dos hilos a la vez: \(Thread.current)")
    }
    private func leaveCompose() { composeEntry.withLock { isComposing = false } }
    #endif

    init(device: MTLDevice, optimizations: RenderOptimizations = .none) {
        self.optimizations = optimizations
        context = Self.makeContext(device: device, name: "CameraComposite", cachesIntermediates: true, workingFormat: .RGBAh)
        liveContext = Self.makeContext(device: device, name: "CameraComposite.live",
                                       cachesIntermediates: optimizations.cachesLiveIntermediates,
                                       workingFormat: optimizations.usesReducedIntermediates ? .RGBA8 : .RGBAh)
    }

    private static func makeContext(device: MTLDevice, name: String, cachesIntermediates: Bool, workingFormat: CIFormat) -> CIContext {
        CIContext(mtlDevice: device, options: [
            // Pixelmator compone y aplica efectos sobre sRGB codificado; extendido para admitir valores > 1 tras la exposición
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB)!,
            .workingFormat: NSNumber(value: workingFormat.rawValue),
            .cacheIntermediates: cachesIntermediates,
            .name: name,
        ])
    }

    /// `galleryPhoto`: la última foto de la fototeca; sin ella, el botón de la galería queda solo con su cristal.
    func compose(backgroundPlacedOnCanvas placedBackground: CIImage, space: DesignSpace, state: CameraSceneState,
                 galleryPhoto: GalleryPhoto? = nil) -> CIImage {
        // Solo pasa con `bakeQueue` y la escena aún en el horno: se ve la imagen de la cámara sin interfaz
        #if DEBUG
        enterCompose()
        defer { leaveCompose() }
        #endif
        lastFrameIsComplete = true
        guard let scene = scene(for: space) else {
            lastFrameIsComplete = false
            return placedBackground.cropped(to: space.pixelExtent)
        }
        prewarmIfNeeded(scene, state: state)
        // El filtro elegido cambia la imagen de la cámara antes que nada: el cristal esmerilado desenfoca ya la imagen filtrada
        let background = state.previewFilter.coreImageName.map { placedBackground.applyingFilter($0) } ?? placedBackground
        // Con otra proporción las barras se ajustan a la toma; con la del documento se usan las formas del .pxd
        let customFrame = state.captureFrame.flatMap { frame in
            Self.isDocumentFrame(frame) ? nil : frame
        }
        let galleryThumbnail = galleryPhoto.map { galleryThumbnail(for: $0, scene: scene) }
        let sheet = CameraStyleSheet.self
        let canvas = space.pixelExtent
        let scale = space.pixelsPerPoint
        let dial = DialFrame(state: state, scene: scene)

        // 1. Cristal esmerilado de barras y cúpula
        var opaqueKeep = scene.barsOpaqueKeep
        var clipKeep = scene.barsClipKeep
        if let customFrame {
            (opaqueKeep, clipKeep) = scene.barKeeps(for: customFrame)
        }
        // Con la escala del zoom (diseño v2) la cúpula del v1 da paso al círculo de la rueda, con el mismo cristal
        let usesZoomWheel = state.zoomDial != nil
        if state.isDialVisible {
            let dome = usesZoomWheel ? scene.zoomWheelCoverage : scene.rasterizer.coverage(.lensDialDome)
            let domeClip = usesZoomWheel ? scene.zoomWheelCoverage : scene.rasterizer.coverage(.lensDialDomeClip)
            opaqueKeep = CompositeKernels.multiplyByInverseCoverage(opaqueKeep, coverage: dial.place(dome), scale: 1)
            clipKeep = CompositeKernels.multiplyByInverseCoverage(clipKeep, coverage: dial.place(domeClip), scale: scene.domeClipAlpha)
        }
        let exposureFactor = CGFloat(pow(2.0, Double(sheet.frostedPanels.sourceExposureEV)))
        let frosted = CompositeKernels.scalePremultiplied(
            background.applyingGaussianBlur(sigma: Double(sheet.frostedPanels.sourceSigma * scale)).cropped(to: canvas),
            red: exposureFactor, green: exposureFactor, blue: exposureFactor, alpha: 1)
        var output = CompositeKernels.frostedComposite(background: background.cropped(to: canvas), frosted: frosted,
                                                       opaqueKeep: opaqueKeep, clipKeep: clipKeep, extent: canvas)

        // 2. Luz de la cúpula: desenfoque completo + exposición + foco, que se desplaza con el selector. La rueda del v2,
        // en cambio, se oscurece con su negro translúcido
        if state.isDialVisible, usesZoomWheel {
            let black = CIImage(color: .black).cropped(to: canvas)
            output = CompositeKernels.mixByCoverage(below: output, above: black, coverage: dial.place(scene.zoomWheelCoverage),
                                                    scale: ZoomDialMetrics.wheelTintOpacity)
        } else if state.isDialVisible {
            let light = sheet.lensDialLight
            let mask = dial.place(scene.rasterizer.coverage(light.mask))
            let blurred = output.applyingGaussianBlur(sigma: Double(light.sigma * scale)).cropped(to: mask.extent)
            output = CompositeKernels.domeLight(base: output, blurred: blurred, mask: mask, exposureEV: light.exposureEV,
                                                spotlight: light.spotlight.offsetBy(designY: dial.offsetPoints), space: space)
        }

        // 3. Velos degradados
        for scrim in sheet.scrims {
            let documentBounds = CameraShapes[scrim.mask].bounds
            guard let customFrame else {
                output = CompositeKernels.scrimDarken(output, coverage: scene.rasterizer.coverage(scrim.mask), recipe: scrim,
                                                      bounds: documentBounds, space: space)
                continue
            }
            // El velo sigue a su barra: se estira o encoge a lo alto hasta el borde de la toma; sin barra, no hay velo
            let bar = Self.bar(replacing: documentBounds, around: customFrame, canvas: sheet.canvasSize)
            guard bar.height > 0.5 else { continue }
            let from = space.pixelRect(fromDesign: documentBounds), to = space.pixelRect(fromDesign: bar)
            let fit = CGAffineTransform(translationX: -from.minX, y: -from.minY)
                .concatenating(CGAffineTransform(scaleX: to.width / from.width, y: to.height / from.height))
                .concatenating(CGAffineTransform(translationX: to.minX, y: to.minY))
            output = CompositeKernels.scrimDarken(output, coverage: scene.rasterizer.coverage(scrim.mask).transformed(by: fit),
                                                  recipe: scrim, bounds: bar, space: space)
        }

        // 4. Obturador
        let beforeShutter = output
        let shutterPress = pressTransform(.shutter, state: state, space: space)
        let shutterStack = scene.shutterStack.transformed(by: shutterPress.transform)
        let shutterVeil = scene.shutterVeil.image.transformed(by: shutterPress.transform)
        let underEffects = CompositeKernels.sourceOver(base: output, layer: shutterStack)
        let clipCoverage = scene.rasterizer.coverage(sheet.shutter.clippedEffects.clipShape).transformed(by: shutterPress.transform)
        // Con el recorte de la fase 2, los efectos reciben solo la zona del obturador más el alcance de sus desenfoques
        let effectInput = optimizations.cropsShutterEffectInput
            ? underEffects.cropped(to: clipCoverage.extent.insetBy(dx: -Self.effectReach(sheet.shutter.clippedEffects.effects, space: space),
                                                             dy: -Self.effectReach(sheet.shutter.clippedEffects.effects, space: space)))
            : underEffects
        let processed = scene.factory.apply(sheet.shutter.clippedEffects.effects, to: effectInput).cropped(to: clipCoverage.extent)
        output = composeInBox(shutterStack.extent.union(clipCoverage.extent).union(shutterVeil.extent), over: output, canvas: canvas) { base in
            let stacked = CompositeKernels.sourceOver(base: base, layer: shutterStack)
            let mixed = CompositeKernels.mixByCoverage(below: stacked, above: processed, coverage: clipCoverage)
            return CompositeKernels.blendLayer(base: mixed, layer: shutterVeil, mode: scene.shutterVeil.mode, opacity: scene.shutterVeil.opacity)
        }

        // 5. Controles de cristal y miniatura de galería, y 6. iconos. Con las mezclas por cajas, el icono que va sobre un
        // solo control se compone en la caja de ese control
        let allIcons = iconLayers(state: state, scene: scene)
        let controlExtents = scene.glassControls.map { control in
            let transform = pressTransform(control.owner, state: state, space: space).transform
            let thumbnailExtent = control.name == .gallery ? galleryThumbnail?.transformed(by: transform).extent : nil
            return control.layers.reduce(thumbnailExtent ?? .null) { $0.union($1.image.transformed(by: transform).extent) }
        }
        let iconsByControl = optimizations.blendsControlsInBoxes
            ? Self.iconsByControl(iconExtents: allIcons.map(\.image.extent), controlExtents: controlExtents) : [:]
        for (index, control) in scene.glassControls.enumerated() {
            let press = pressTransform(control.owner, state: state, space: space)
            let ownIcons = (iconsByControl[index] ?? []).map { allIcons[$0].image }
            let box = ownIcons.reduce(controlExtents[index]) { $0.union($1.extent) }
            output = composeInBox(box, over: output, canvas: canvas) { base in
                var result = base
                for layer in control.layers {
                    result = CompositeKernels.blendLayer(base: result, layer: layer.image.transformed(by: press.transform),
                                                         mode: layer.mode, opacity: layer.opacity * press.opacity)
                }
                if control.name == .gallery, let thumbnail = galleryThumbnail {
                    result = CompositeKernels.sourceOver(base: result, layer: CompositeKernels.scaleOpacity(thumbnail.transformed(by: press.transform), by: press.opacity))
                }
                return ownIcons.reduce(result) { CompositeKernels.sourceOver(base: $0, layer: $1) }
            }
        }
        let boxedIcons = Set(iconsByControl.values.joined())
        output = composeIcons(allIcons.indices.filter { !boxedIcons.contains($0) }.map { allIcons[$0] }, over: output, scene: scene)

        // 7. Light leak del obturador (equivalente medido del preset LightLeakRigel)
        output = CompositeKernels.multiplyByTintMasked(output, tint: scene.leakTint.transformed(by: shutterPress.transform),
                                                       mask: scene.rasterizer.coverage(sheet.shutter.lightLeak.mask).transformed(by: shutterPress.transform))
        // Pulsado, el obturador entero (pila, efectos y light leak) se oscurece dentro de su aro, sin cambiar de tamaño
        if shutterPress.darkening > 0.0001 {
            let rim = scene.rasterizer.coverage(.shutterRim).transformed(by: shutterPress.transform)
            output = CompositeKernels.mixByCoverage(below: output, above: CompositeKernels.darken(output.cropped(to: rim.extent), by: shutterPress.darkening),
                                                    coverage: rim)
        }
        // En modo vídeo el obturador pasa a ser el botón de grabar (grabar.pxd), con un fundido y oscurecido igual al pulsarlo
        let record = CGFloat(min(max(state.recordButtonAmount, 0), 1))
        let recordButton = record > 0.0001 ? scene.recordButton(mode: bakeMode) : nil
        if record > 0.0001, recordButton == nil { lastFrameIsComplete = false }
        if let button = recordButton {
            let region = button.extent
            let recordOutput = CompositeKernels.sourceOver(base: beforeShutter.cropped(to: region),
                                                           layer: CompositeKernels.darken(button, by: shutterPress.darkening))
            output = CompositeKernels.mixByCoverage(below: output, above: recordOutput, coverage: CIImage(color: .white).cropped(to: region),
                                                    scale: record)
        }

        // 8. Marcas y textos del selector, girados sobre su pista y recortados por la cúpula
        // (con la escala del zoom en lugar de las marcas del documento cuando la app la pasa)
        if state.isDialVisible {
            if let zoomDial = state.zoomDial {
                output = composeZoomDial(zoomDial, over: output, scene: scene, dial: dial)
            } else {
                output = composeDialElements(over: output, scene: scene, dial: dial, state: state)
            }
        }

        // 9. Hoja de ajustes (CámaraMenú.pxd), por encima de toda la pantalla
        if state.settingsSheet.isVisible {
            output = composeSettingsSheet(over: output, space: space, state: state.settingsSheet)
        }
        return output.cropped(to: canvas)
    }

    /// Iconos con su halo o sombra: encendidos en amarillo (o rojo), oscurecidos al pulsar y girados según la orientación
    /// del teléfono. La app dibuja sus propios símbolos con la receta del documento; el estado del documento, los del .pxd.
    private func iconLayers(state: CameraSceneState, scene: PreparedScene) -> [(key: IconLayerKey, image: CIImage)] {
        let space = scene.space
        let iconRotation = CGFloat(-state.iconRotationDegrees * .pi / 180)  // horario en diseño (y hacia abajo) = negativo en Core Image
        var iconLayers: [(key: IconLayerKey, image: CIImage)] = []
        for (index, icon) in scene.icons.enumerated() {
            let fallbacksBefore = iconFallbackCount
            let press = pressTransform(icon.owner, state: state, space: space)
            let symbol = state.iconSymbols[icon.owner]
            guard var image = symbol.map({ appIcon(icon, symbol: $0, color: nil, scene: scene) }) ?? icon.image else { continue }
            let active = CGFloat(min(max(state.activeAmount(of: icon.owner), 0), 1))
            // Los iconos que la app dibuja con su propio símbolo pueden encenderse aunque el documento no tenga variante
            // amarilla (el de ajustes de captura hace de pausa al grabar). En el estado del documento `active` es 0
            if icon.activeImage != nil || symbol != nil, active > 0.0001 {
                let color = state.tint(of: icon.owner) == .warning ? CameraMotionTokens.warningIconColor : CameraMotionTokens.activeIconColor
                let activeImage = symbol.map { appIcon(icon, symbol: $0, color: color, scene: scene) } ?? icon.activeImage
                if let activeImage {
                    image = CompositeKernels.mixByCoverage(below: image, above: activeImage, coverage: CIImage(color: .white), scale: active)
                }
            }
            image = CompositeKernels.darken(image, by: press.darkening)
            let rotation = abs(iconRotation) > 0.0001
                ? CGAffineTransform(translationX: -icon.pivot.x, y: -icon.pivot.y)
                    .concatenating(CGAffineTransform(rotationAngle: iconRotation))
                    .concatenating(CGAffineTransform(translationX: icon.pivot.x, y: icon.pivot.y))
                : .identity
            let enabled = state.disabledIcons.contains(icon.owner) ? CameraMotionTokens.disabledIconOpacity : 1
            let opacity = press.opacity * enabled * CGFloat(min(max(state.iconOpacity, 0), 1))
            let transform = press.transform.concatenating(rotation)
            let key = IconLayerKey(index: index, symbol: symbol, isFinal: iconFallbackCount == fallbacksBefore,
                                   active: Double(active), tint: state.tint(of: icon.owner) == .warning,
                                   darkening: Double(press.darkening), opacity: Double(opacity),
                                   transform: [transform.a, transform.b, transform.c, transform.d, transform.tx, transform.ty].map(Double.init))
            iconLayers.append((key, CompositeKernels.scaleOpacity(image.transformed(by: transform), by: opacity)))
        }
        return iconLayers
    }

    /// Aplica `blend` sobre `base`. Con `blendsControlsInBoxes`, solo dentro de `extent` (las capas ya traen el margen de su
    /// halo o sombra) llevado a píxeles enteros: la caja se calcula en su propio intermedio y se pone encima con source-over.
    /// Core Image no puede entonces fusionar esas mezclas en el kernel que recorre la pantalla entera. La base es opaca, así
    /// que la caja también, y source-over la sustituye tal cual.
    private func composeInBox(_ extent: CGRect, over base: CIImage, canvas: CGRect, blend: (CIImage) -> CIImage) -> CIImage {
        guard optimizations.blendsControlsInBoxes else { return blend(base) }
        let box = extent.integral.intersection(canvas)
        guard !box.isEmpty else { return base }
        return CompositeKernels.sourceOver(base: base, layer: blend(base.cropped(to: box)).cropped(to: box).insertingIntermediate())
    }

    /// Qué iconos (por índice) se pueden componer en la caja de cada control sin cambiar el resultado: los que tocan un solo
    /// control y ningún otro icono. Los demás se dibujan después de todos los controles, como en el documento.
    nonisolated static func iconsByControl(iconExtents: [CGRect], controlExtents: [CGRect]) -> [Int: [Int]] {
        var result: [Int: [Int]] = [:]
        // Las cajas crecen a píxeles enteros: se comparan ya redondeadas
        let icons = iconExtents.map(\.integral), controls = controlExtents.map(\.integral)
        for (index, extent) in icons.enumerated() {
            let touched = controls.indices.filter { controls[$0].intersects(extent) }
            let touchesAnotherIcon = icons.indices.contains { $0 != index && icons[$0].intersects(extent) }
            if touched.count == 1, !touchesAnotherIcon { result[touched[0], default: []].append(index) }
        }
        return result
    }

    /// Solo la hoja de ajustes sobre una base ya compuesta. La prueba de fidelidad la usa sobre la foto aplanada de CámaraMenú.pxd.
    func composeSettingsSheet(over base: CIImage, space: DesignSpace, state: SettingsSheetState) -> CIImage {
        guard let scene = scene(for: space) else { return base }
        let sheet = scene.settingsSheet
        let recipe = SettingsSheetStyleSheet.self
        let offsetPoints = (1 - state.presentation) * Double(CameraMotionTokens.sheetTravel)
        // Hacia abajo en diseño es hacia abajo en Core Image (y hacia arriba): traslación negativa
        let growth = CGFloat(min(max(state.growth, 0), 1))
        let growthScale = CameraMotionTokens.sheetInitialScale + (1 - CameraMotionTokens.sheetInitialScale) * growth
        let anchor = space.pixelPoint(fromDesign: CameraMotionTokens.sheetGrowthAnchor)
        // Primero el arrastre y después la escala desde la píldora Foto/Vídeo: al recogerse tras un arrastre vuelve igual a ella
        let slide = CGAffineTransform(translationX: 0, y: -offsetPoints * space.pixelsPerPoint)
            .concatenating(CGAffineTransform(translationX: -anchor.x, y: -anchor.y))
            .concatenating(CGAffineTransform(scaleX: growthScale, y: growthScale))
            .concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y))
        let growthOpacity = CGFloat(min(Double(growth) / CameraMotionTokens.sheetGrowthFadeFraction, 1))
        let opacity = CGFloat(min(max(state.opacity, 0), 1)) * growthOpacity

        let panelCoverage = sheet.panelCoverage.transformed(by: slide)
        let grabber = sheet.grabber.image.transformed(by: slide)
        // Cada opción: su círculo, que se mezcla con el panel, y su glifo y su texto, que van encima con source-over
        var options: [(circle: CIImage, mode: BlendMode, opacity: CGFloat, contents: [CIImage])] = []
        // Hoja desplazada: las opciones se recortan a la ventana de las tres filas, ya movida con la hoja
        let viewport = space.pixelRect(fromDesign: SettingsSheetLayout.viewport).applying(slide)
        let optionCount = max(sheet.options.count, (state.optionContents.keys.max() ?? -1) + 1)
        for index in 0..<optionCount {
            let option = sheet.options[SettingsSheetLayout.recipeIndex(of: index)]
            let content = state.optionContents[index]
            let shift = SettingsSheetLayout.rowShift(of: index) - CGFloat(state.scrollOffset)
            // Una opción sin receta propia solo existe con el contenido de la app
            if index >= sheet.options.count, content == nil { continue }
            let isMoved = abs(shift) > 0.0001
            let center = CGPoint(x: option.center.x, y: option.center.y + shift)
            let transform = optionPressTransform(center: center, amount: state.pressAmount(ofOption: index), space: space)
                .concatenating(CGAffineTransform(translationX: 0, y: -shift * space.pixelsPerPoint))
                .concatenating(slide)
            let clip = { (image: CIImage) in isMoved ? image.cropped(to: viewport) : image }
            let on = CGFloat(state.onAmount(ofOption: index))
            let contentOpacity = opacity * (CameraMotionTokens.optionOffOpacity + (1 - CameraMotionTokens.optionOffOpacity) * on)
            // La app pone sus símbolos y textos con la receta del documento; el estado del documento conserva los del .pxd
            var glyph = content.map { content in
                optionContent("glyph|\(index)") { scene.settingsOptionGlyph(option, glyph: content.glyph, highlighted: false, mode: $0) }
            } ?? option.glyph
            // Encendida, el glifo se funde hacia su variante amarilla, como los iconos de la barra superior
            if let content, content.highlight > 0.0001, let base = glyph,
               let highlighted = optionContent("highlighted|\(index)", bake: {
                   scene.settingsOptionGlyph(option, glyph: content.glyph, highlighted: true, mode: $0)
               }) {
                glyph = CompositeKernels.mixByCoverage(below: base, above: highlighted, coverage: CIImage(color: .white),
                                                       scale: CGFloat(min(content.highlight, 1)))
            }
            let label = content.map { content in
                optionContent("label|\(index)") { scene.settingsOptionLabel(option, text: content.label, mode: $0) }
            } ?? option.label
            let contents = [glyph, label].compactMap { $0 }.map {
                CompositeKernels.scaleOpacity(clip($0.transformed(by: transform)), by: contentOpacity)
            }
            options.append((clip(option.circle.image.transformed(by: transform)), option.circle.mode, option.circle.opacity * opacity, contents))
        }
        // Con las mezclas por cajas, la hoja entera va en una caja y cada opción en la suya dentro de ella: así cada píxel de
        // la hoja lee una textura por opción y no sus tres capas. Las opciones fuera de la ventana quedan vacías
        let optionExtents = options.map { option in option.contents.reduce(option.circle.extent) { $0.union($1.extent) } }
        let sheetBox = optionExtents.reduce(panelCoverage.extent.union(grabber.extent)) { $0.union($1) }
        return composeInBox(sheetBox, over: base, canvas: space.pixelExtent) { base in
            var output = CompositeKernels.settingsPanel(base, coverage: panelCoverage, opacity: opacity, recipe: recipe.panel,
                                                        placement: SettingsPanelPlacement(anchor: CameraMotionTokens.sheetGrowthAnchor,
                                                                                          scale: growthScale, offsetY: offsetPoints),
                                                        space: space)
            output = CompositeKernels.blendLayer(base: output, layer: grabber, mode: sheet.grabber.mode, opacity: sheet.grabber.opacity * opacity)
            for (option, extent) in zip(options, optionExtents) {
                output = composeInBox(extent, over: output, canvas: space.pixelExtent) { base in
                    let circled = CompositeKernels.blendLayer(base: base, layer: option.circle, mode: option.mode, opacity: option.opacity)
                    return option.contents.reduce(circled) { CompositeKernels.sourceOver(base: $0, layer: $1) }
                }
            }
            return output
        }
    }

    /// La toma de la proporción por omisión coincide con el hueco del documento: se dibujan las formas del .pxd.
    private static func isDocumentFrame(_ frame: CGRect) -> Bool {
        let document = CaptureFrameGeometry.documentFrame
        return abs(frame.minX - document.minX) < 0.01 && abs(frame.minY - document.minY) < 0.01
            && abs(frame.maxX - document.maxX) < 0.01 && abs(frame.maxY - document.maxY) < 0.01
    }

    /// La barra que sustituye a la del documento (arriba o abajo) con otra toma: del borde del lienzo al de la toma.
    private static func bar(replacing documentBar: CGRect, around frame: CGRect, canvas: CGSize) -> CGRect {
        if documentBar.midY < CaptureFrameGeometry.documentFrame.midY {
            return CGRect(x: documentBar.minX, y: 0, width: documentBar.width, height: max(frame.minY, 0))
        }
        return CGRect(x: documentBar.minX, y: frame.maxY, width: documentBar.width, height: max(canvas.height - frame.maxY, 0))
    }

    private func optionPressTransform(center designCenter: CGPoint, amount: Double, space: DesignSpace) -> CGAffineTransform {
        guard abs(amount) > 0.0001 else { return .identity }
        let factor = 1 - (1 - CameraMotionTokens.optionPress.scale) * CGFloat(amount)
        let center = space.pixelPoint(fromDesign: designCenter)
        return CGAffineTransform(translationX: -center.x, y: -center.y)
            .concatenating(CGAffineTransform(scaleX: factor, y: factor))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
    }

    private func composeDialElements(over base: CIImage, scene: PreparedScene, dial: DialFrame, state: CameraSceneState) -> CIImage {
        let track = CameraStyleSheet.lensDialTrack
        let domeCoverage = dial.place(scene.rasterizer.coverage(.lensDialDomeClip), applyingOpacity: false)
        var output = base
        for placement in LensDialGeometry.placements(rotationDegrees: state.dialRotationDegrees, track: track,
                                                     fadeStartDegrees: CameraMotionTokens.dialFadeStartDegrees,
                                                     fadeEndDegrees: CameraMotionTokens.dialFadeEndDegrees) {
            let isTick = placement.kind == .tick
            let image = isTick ? scene.dialTick : scene.dialLabel
            let rest = scene.space.pixelPoint(fromDesign: isTick ? track.tick.restCenter : track.label.restCenter)
            let target = scene.space.pixelPoint(fromDesign: placement.center)
            let placed = image.transformed(by: CGAffineTransform(translationX: -rest.x, y: -rest.y)
                .concatenating(CGAffineTransform(rotationAngle: placement.orientationDegrees * .pi / 180))
                .concatenating(CGAffineTransform(translationX: target.x, y: target.y))
                .concatenating(dial.transform))
            let faded = CompositeKernels.scaleOpacity(placed, by: placement.visibility * state.dialOpacity)
            let clipped = CompositeKernels.maskByCoverage(faded, coverage: domeCoverage).cropped(to: scene.dialVisibleRect)
            output = CompositeKernels.sourceOver(base: output, layer: clipped)
        }
        return output
    }

    /// Escala del zoom sobre la cúpula: marcas cortas y largas (las de las lentes) con el estilo de la marca del
    /// documento, el factor de cada lente a lo largo del radio, la marca fija del centro y la lectura actual en amarillo
    /// (diseño v2, MainZoom). La escala gira bajo la marca del centro según el zoom.
    private func composeZoomDial(_ zoomDial: ZoomDialState, over base: CIImage, scene: PreparedScene, dial: DialFrame) -> CIImage {
        let space = scene.space
        let wheelCoverage = dial.place(scene.zoomWheelCoverage, applyingOpacity: false)
        let tickBounds = CameraShapes[.lensTickCenter].bounds
        // Las marcas se hornean en el sitio de la marca del documento: se colocan desde su extremo exterior
        let tickAnchor = space.pixelPoint(fromDesign: CGPoint(x: tickBounds.midX, y: tickBounds.minY))
        let fadeEnd = ZoomDialMetrics.fadeEndDegrees(visibleUpTo: CameraShapes[.frostedBarBottom].bounds.minY)
        let fadeStart = fadeEnd - CameraMotionTokens.zoomDialFadeDegrees
        var layers: [CIImage] = []

        func visibility(atDegrees angle: Double) -> Double {
            1 - Smoothstep.unit((abs(angle) - fadeStart) / (fadeEnd - fadeStart))
        }
        func draw(_ image: CIImage, transform: CGAffineTransform, opacity: Double) {
            let placed = image.transformed(by: transform.concatenating(dial.transform))
            let faded = CompositeKernels.scaleOpacity(placed, by: CGFloat(opacity) * dial.opacity)
            layers.append(CompositeKernels.maskByCoverage(faded, coverage: wheelCoverage).cropped(to: scene.dialVisibleRect))
        }
        /// Una marca que cuelga del radio de las marcas, acortada a `length` con el extremo exterior fijo.
        func drawTick(_ image: CIImage, atDegrees angle: Double, length: CGFloat, opacity: Double) {
            let target = space.pixelPoint(fromDesign: ZoomDialMetrics.point(atDegrees: angle, radius: ZoomDialMetrics.tickOuterRadius))
            draw(image, transform: CGAffineTransform(translationX: -tickAnchor.x, y: -tickAnchor.y)
                .concatenating(CGAffineTransform(scaleX: 1, y: length))
                .concatenating(CGAffineTransform(rotationAngle: angle * .pi / 180))
                .concatenating(CGAffineTransform(translationX: target.x, y: target.y)), opacity: opacity)
        }
        /// Un texto radial que empieza `inset` puntos más hacia dentro que el factor del documento.
        func drawText(_ text: PreparedScene.ZoomDialText, atDegrees angle: Double, inset: CGFloat, opacity: Double) {
            let start = ZoomDialMetrics.point(atDegrees: angle, radius: ZoomDialMetrics.factorOuterRadius - inset)
            let target = space.pixelPoint(fromDesign: start)
            draw(text.image, transform: CGAffineTransform(rotationAngle: angle * .pi / 180)
                .concatenating(CGAffineTransform(translationX: target.x, y: target.y)), opacity: opacity)
        }

        let capHeight = ZoomDialMetrics.factorCapHeight
        let focalCapHeight = ZoomDialMetrics.focalCapHeight
        let gap = ZoomDialMetrics.focalGap
        let layout = zoomDial.layout

        for mark in ZoomDialScale.marks(for: layout) {
            let angle = ZoomDialScale.angle(ofZoom: mark.zoom, currentZoom: zoomDial.zoom)
            let fade = visibility(atDegrees: angle)
            guard fade > 0.001 else { continue }
            let isLens = mark.kind == .lens
            let length = isLens ? 1 : CameraMotionTokens.zoomDialMinorTickLength
            drawTick(scene.zoomDialTick, atDegrees: angle, length: length,
                     opacity: fade * (isLens ? 1 : CameraMotionTokens.zoomDialMinorTickOpacity))
        }

        // Marca fija del centro, en amarillo y entera, por encima de la marca de la escala que pase por debajo
        drawTick(scene.zoomDialCenterTick, atDegrees: 0, length: 1, opacity: 1)

        // Factores de las lentes y del zoom máximo, con su «×» como en el diseño v2; se apartan del centro para dejar sitio
        // a la lectura actual
        var labelled = layout.stops.map(\.zoom)
        if !labelled.contains(where: { abs($0 - layout.maximumZoom) < 0.001 }) { labelled.append(layout.maximumZoom) }
        let clear = CameraMotionTokens.zoomDialCenterClearDegrees
        for zoom in labelled {
            let angle = ZoomDialScale.angle(ofZoom: zoom, currentZoom: zoomDial.zoom)
            let fade = visibility(atDegrees: angle) * Smoothstep.unit((abs(angle) - clear / 2) / (clear / 2))
            guard fade > 0.001 else { continue }
            if let factor = zoomDialText("lens|\(zoom)", scene: scene, string: ZoomDialScale.factorText(zoom, showsTimes: true),
                                         capHeight: capHeight, highlighted: false) {
                drawText(factor, atDegrees: angle, inset: 0, opacity: fade)
            }
        }

        // Lectura actual en amarillo bajo la marca del centro: el factor y, más pequeña y tenue, la focal. Mientras se
        // hornea el texto de un zoom nuevo sigue el del anterior
        if let current = zoomDialText("current", scene: scene, string: ZoomDialScale.factorText(zoomDial.zoom, showsTimes: true),
                                      capHeight: capHeight, highlighted: true) {
            drawText(current, atDegrees: 0, inset: 0, opacity: 1)
            if let currentFocal = zoomDialText("focal", scene: scene,
                                               string: ZoomDialScale.dialFocalText(layout.focalLength(atZoom: zoomDial.zoom)),
                                               capHeight: focalCapHeight, highlighted: true) {
                drawText(currentFocal, atDegrees: 0, inset: current.length + gap, opacity: DesignV2StyleSheet.Zoom.currentFocalLabel.opacity)
            }
        }
        if let bakeQueue, !hasPrewarmedZoomDial {
            hasPrewarmedZoomDial = true
            prewarmZoomDialTexts(layout: layout, scene: scene, mode: .inBackground(bakeQueue))
        }
        // Todas en una sola caja: con una por marca, la composición final seguiría leyendo cada marca en la pantalla entera
        let box = layers.reduce(CGRect.null) { $0.union($1.extent) }
        return composeInBox(box, over: base, canvas: space.pixelExtent) { base in
            layers.reduce(base) { CompositeKernels.sourceOver(base: $0, layer: $1) }
        }
    }

    private struct PressTransform {
        let transform: CGAffineTransform
        let opacity: CGFloat
        /// Fracción de luminosidad que se quita, ya multiplicada por la pulsación.
        let darkening: CGFloat
    }

    private func pressTransform(_ control: CameraControl, state: CameraSceneState, space: DesignSpace) -> PressTransform {
        let amount = CGFloat(state.pressAmount(of: control))
        guard abs(amount) > 0.0001 else { return PressTransform(transform: .identity, opacity: 1, darkening: 0) }
        let feedback = control.pressFeedback
        let factor = 1 - (1 - feedback.scale) * amount
        let center = space.pixelPoint(fromDesign: CGPoint(x: control.visualFrame.midX, y: control.visualFrame.midY))
        let transform = CGAffineTransform(translationX: -center.x, y: -center.y)
            .concatenating(CGAffineTransform(scaleX: factor, y: factor))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
        // El rebote al soltar lleva la pulsación un poco por debajo de 0: no debe aclarar
        return PressTransform(transform: transform, opacity: min(max(1 - (1 - feedback.opacity) * amount, 0), 1),
                              darkening: min(max(feedback.darkening * amount, 0), 1))
    }

    /// Desplazamiento vertical y opacidad del selector durante su entrada y salida.
    private struct DialFrame {
        let offsetPoints: Double
        let transform: CGAffineTransform
        let opacity: CGFloat
        let visibleRect: CGRect

        init(state: CameraSceneState, scene: PreparedScene) {
            offsetPoints = (1 - state.dialPresentation) * Double(CameraMotionTokens.dialTravel)
            // Hacia abajo en diseño es hacia abajo en Core Image (y hacia arriba): traslación negativa
            transform = CGAffineTransform(translationX: 0, y: -offsetPoints * scene.space.pixelsPerPoint)
            opacity = CGFloat(state.dialOpacity)
            visibleRect = scene.dialVisibleRect
        }

        func place(_ coverage: CIImage, applyingOpacity: Bool = true) -> CIImage {
            let moved = coverage.transformed(by: transform).cropped(to: visibleRect)
            return applyingOpacity ? CompositeKernels.scaleOpacity(moved, by: opacity) : moved
        }
    }

    private func scene(for space: DesignSpace) -> PreparedScene? {
        if let preparedScene, preparedScene.space == space { return preparedScene }
        let context = context
        let scene: PreparedScene
        if let bakeQueue {
            if sceneInProgress?.space != space {
                let result = BakeResult<PreparedScene>()
                sceneInProgress = (space, result)
                bakeQueue.async {
                    result.value = RenderSignposts.interval("Hornear escena") { PreparedScene(space: space, context: context) }
                }
            }
            guard let baked = sceneInProgress?.result.value else { return nil }
            sceneInProgress = nil
            scene = baked
        } else {
            scene = RenderSignposts.interval("Hornear escena") { PreparedScene(space: space, context: context) }
        }
        preparedScene = scene
        hasPrewarmedScene = false
        lastAppIcons = [:]
        lastOptionContents = [:]
        lastZoomDialTexts = [:]
        hasPrewarmedZoomDial = false
        galleryThumbnailCache = nil
        previousIconKeys = nil
        mergedIconBakes = []
        return scene
    }

    /// Con `bakeQueue`, en cuanto hay escena se encargan las capas que se verán enseguida: los símbolos actuales de la
    /// barra superior (blancos y encendidos), los glifos y textos de las opciones de la hoja (en los dos estados de los
    /// interruptores) y el botón de grabar. Así abrir la hoja o encender un icono no tiene que esperar al horno.
    private func prewarmIfNeeded(_ scene: PreparedScene, state: CameraSceneState) {
        guard let bakeQueue, !hasPrewarmedScene else { return }
        hasPrewarmedScene = true
        let mode = BakeMode.inBackground(bakeQueue)
        // La cola es en serie: primero los símbolos tal como se ven ahora, después sus variantes encendidas
        let appIcons = scene.icons.compactMap { icon in state.iconSymbols[icon.owner].map { (icon, $0) } }
        for (icon, symbol) in appIcons {
            _ = scene.appIcon(icon, symbol: symbol, color: nil, mode: mode)
        }
        for (icon, symbol) in appIcons {
            _ = scene.appIcon(icon, symbol: symbol, color: CameraMotionTokens.activeIconColor, mode: mode)
            // El color de aviso solo en los iconos que la app tiñe (el flash)
            if state.iconTints[icon.owner] != nil {
                _ = scene.appIcon(icon, symbol: symbol, color: CameraMotionTokens.warningIconColor, mode: mode)
            }
        }
        for (index, content) in state.settingsSheet.optionContents {
            let option = scene.settingsSheet.options[SettingsSheetLayout.recipeIndex(of: index)]
            var glyphs = [content.glyph]
            if let sheetOption = SettingsSheetOption(rawValue: index) {
                glyphs += [sheetOption.glyph(isOn: true), sheetOption.glyph(isOn: false)]
            }
            for glyph in glyphs {
                _ = scene.settingsOptionGlyph(option, glyph: glyph, highlighted: false, mode: mode)
                _ = scene.settingsOptionGlyph(option, glyph: glyph, highlighted: true, mode: mode)
            }
            _ = scene.settingsOptionLabel(option, text: content.label, mode: mode)
        }
        _ = scene.recordButton(mode: mode)
    }

    /// Hasta dónde llega, en píxeles, lo que los desenfoques de `effects` toman de alrededor: 3,5 sigmas de cada uno, como el
    /// margen con que `LayerImageFactory` recorta sus desenfoques, más un píxel por redondeo.
    private static func effectReach(_ effects: [EffectToken], space: DesignSpace) -> CGFloat {
        let sigmaPoints = effects.reduce(CGFloat(0)) { reach, effect in
            switch effect {
            case .bloom(let sigma, _), .gaussianBlur(let sigma): reach + sigma
            case .tiltShift(let token): reach + token.maxSigma
            default: reach
            }
        }
        return ceil(sigmaPoints * space.pixelsPerPoint * 3.5) + 1
    }

    /// Lo que distingue el aspecto de un icono en un fotograma: si no cambia de un fotograma al siguiente, el icono está quieto.
    struct IconLayerKey: Hashable {
        let index: Int
        let symbol: String?
        /// Falso si se dibuja el símbolo anterior mientras se hornea el nuevo: ese icono aún va a cambiar.
        let isFinal: Bool
        let active: Double
        let tint: Bool
        let darkening: Double
        let opacity: Double
        let transform: [Double]
    }

    /// Grupos de iconos horneados que se guardan: cubren los estados y orientaciones recientes sin crecer sin límite.
    private static let mergedIconBakeLimit = 8

    /// Los iconos son capas normales consecutivas, y «normal» (source-over premultiplicado) es asociativo:
    /// `((fondo ∘ A) ∘ B) = fondo ∘ (A ∘ B)`. Con `mergesNormalLayers`, los iconos quietos se hornean juntos, por filas,
    /// y se componen en una sola lectura por grupo; los que se animan (pulsación, encendido, giro) o esperan su símbolo se
    /// dibujan aparte, encima. Sin el horneado listo, o si un icono animado se solapa con uno quieto, todos van como siempre.
    private func composeIcons(_ layers: [(key: IconLayerKey, image: CIImage)], over base: CIImage, scene: PreparedScene) -> CIImage {
        let separately = { layers.reduce(base) { CompositeKernels.sourceOver(base: $0, layer: $1.image) } }
        guard optimizations.mergesNormalLayers else { return separately() }
        let keys = layers.map(\.key)
        let previous = previousIconKeys.map { Dictionary($0.map { ($0.index, $0) }, uniquingKeysWith: { first, _ in first }) }
        previousIconKeys = keys
        let isStill = layers.map { layer in layer.key.isFinal && (previous.map { $0[layer.key.index] == layer.key } ?? true) }
        let still = layers.indices.filter { isStill[$0] }
        let moving = layers.indices.filter { !isStill[$0] }
        guard still.count > 1 else { return separately() }
        // Dibujar los animados después solo es exacto si no se solapan con los quietos
        let stillExtents = still.map { layers[$0].image.extent }
        if moving.contains(where: { index in stillExtents.contains { $0.intersects(layers[index].image.extent) } }) {
            return separately()
        }
        guard let groups = mergedIcons(still.map { layers[$0] }, scene: scene) else { return separately() }
        let merged = groups.reduce(base) { CompositeKernels.sourceOver(base: $0, layer: $1) }
        return moving.reduce(merged) { CompositeKernels.sourceOver(base: $0, layer: layers[$1].image) }
    }

    /// Los iconos quietos horneados por filas (los que se solapan en vertical van en el mismo grupo, en su orden), o `nil`
    /// mientras la cola los hornea. Sin cola se hornean en el momento.
    private func mergedIcons(_ layers: [(key: IconLayerKey, image: CIImage)], scene: PreparedScene) -> [CIImage]? {
        let key = layers.map(\.key)
        if let found = mergedIconBakes.firstIndex(where: { $0.key == key }) {
            let entry = mergedIconBakes.remove(at: found)
            mergedIconBakes.insert(entry, at: 0)
            return entry.result.value
        }
        let images = layers.map(\.image)
        let result = BakeResult<[CIImage]>()
        mergedIconBakes.insert((key, result), at: 0)
        if mergedIconBakes.count > Self.mergedIconBakeLimit { mergedIconBakes.removeLast() }
        let factory = scene.factory
        let bake = { @Sendable in
            RenderSignposts.interval("Hornear iconos fusionados") {
                Self.rows(of: images).map { row in
                    let extent = row.reduce(CGRect.null) { $0.union($1.extent) }
                    let stack = row.dropFirst().reduce(row[0]) { CompositeKernels.sourceOver(base: $0, layer: $1, extent: extent) }
                    return factory.bake(stack)
                }
            }
        }
        guard let bakeQueue else {
            result.value = bake()
            return result.value
        }
        bakeQueue.async { result.value = bake() }
        return nil
    }

    /// Agrupa las capas cuyas cajas se solapan en vertical, sin cambiar su orden dentro de cada grupo. Dos grupos no se
    /// solapan, así que su orden entre sí no importa.
    nonisolated static func rows(of images: [CIImage]) -> [[CIImage]] {
        var rows: [(range: ClosedRange<CGFloat>, images: [CIImage])] = []
        for image in images {
            var range = image.extent.minY...image.extent.maxY
            var members = [image]
            // Une todos los grupos que toca, manteniendo el orden original por posición de la primera capa de cada uno
            let touching = rows.indices.filter { rows[$0].range.overlaps(range) }
            for index in touching.reversed() {
                let row = rows.remove(at: index)
                range = min(range.lowerBound, row.range.lowerBound)...max(range.upperBound, row.range.upperBound)
                members = row.images + members
            }
            rows.append((range, members))
        }
        return rows.map(\.images)
    }

    /// El icono de la app ya horneado o, mientras se hornea, el último que se dibujó para ese icono y ese color.
    private func appIcon(_ icon: PreparedScene.Icon, symbol: String, color: RGBA?, scene: PreparedScene) -> CIImage? {
        let slot = "\(icon.owner)|\(color.map { "\($0.red),\($0.green),\($0.blue)" } ?? "document")"
        if let image = scene.appIcon(icon, symbol: symbol, color: color, mode: bakeMode) {
            lastAppIcons[slot] = image
            return image
        }
        lastFrameIsComplete = false
        iconFallbackCount += 1
        return lastAppIcons[slot]
    }

    /// Un texto de la escala del zoom ya horneado o, mientras se hornea, el último que se dibujó en ese sitio.
    private func zoomDialText(_ slot: String, scene: PreparedScene, string: String, capHeight: CGFloat,
                              highlighted: Bool) -> PreparedScene.ZoomDialText? {
        if let text = scene.zoomDialText(string, capHeight: capHeight, highlighted: highlighted, mode: bakeMode) {
            lastZoomDialTexts[slot] = text
            return text
        }
        lastFrameIsComplete = false
        return lastZoomDialTexts[slot]
    }

    /// La primera vez que se ve la escala se encargan las lecturas de todo su recorrido, a pasos de 0,1×: así, al girarla,
    /// casi todos los textos ya están horneados.
    private func prewarmZoomDialTexts(layout: LensLayout, scene: PreparedScene, mode: BakeMode) {
        let capHeight = ZoomDialMetrics.factorCapHeight
        for stop in layout.stops.map(\.zoom) + [layout.maximumZoom] {
            _ = scene.zoomDialText(ZoomDialScale.factorText(stop, showsTimes: true), capHeight: capHeight, highlighted: false, mode: mode)
        }
        var zoom = layout.minimumZoom
        while zoom <= layout.maximumZoom + 0.0001 {
            _ = scene.zoomDialText(ZoomDialScale.factorText(zoom, showsTimes: true), capHeight: capHeight, highlighted: true, mode: mode)
            _ = scene.zoomDialText(ZoomDialScale.dialFocalText(layout.focalLength(atZoom: zoom)), capHeight: ZoomDialMetrics.focalCapHeight,
                                   highlighted: true, mode: mode)
            zoom = ((zoom + 0.1) * 10).rounded() / 10
        }
    }

    /// Un glifo o texto de opción ya horneado o, mientras se hornea, el último que se dibujó en ese sitio.
    private func optionContent(_ slot: String, bake: (BakeMode) -> CIImage?) -> CIImage? {
        if let image = bake(bakeMode) {
            lastOptionContents[slot] = image
            return image
        }
        lastFrameIsComplete = false
        return lastOptionContents[slot]
    }

    private func galleryThumbnail(for photo: GalleryPhoto, scene: PreparedScene) -> CIImage {
        if let galleryThumbnailCache, galleryThumbnailCache.identifier == photo.identifier { return galleryThumbnailCache.image }
        let image = scene.galleryThumbnail(from: photo.image)
        galleryThumbnailCache = (photo.identifier, image)
        return image
    }
}

/// Un valor que otra cola deja listo; quien lo espera lo consulta en cada fotograma sin bloquearse.
// @unchecked: `value` solo se lee y escribe con `lock`.
nonisolated final class BakeResult<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Value?

    var value: Value? {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }
}
