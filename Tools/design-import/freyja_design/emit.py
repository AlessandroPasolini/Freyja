"""Emisores: Swift (tokens y trazados), JSON de la hoja de estilos y valores de referencia para las pruebas."""
from __future__ import annotations

import json

HEADER = '// GENERADO por Tools/design-import/generate.py desde Design/Cámara copia.pxd y Design/CámaraMenú.pxd. No editar: regenerar.\n'
BLEND = {'normal': '.normal', 'screen': '.screen', 'overlay': '.overlay', 'luminosity': '.luminosity'}


def num(value, digits=6):
    text = f'{float(value):.{digits}f}'.rstrip('0').rstrip('.')
    return '0' if text in ('-0', '', '-') else text


def rgba(c): return 'RGBA(red: %s, green: %s, blue: %s, alpha: %s)' % tuple(num(v) for v in c)
def point(p): return f'CGPoint(x: {num(p[0], 4)}, y: {num(p[1], 4)})'
def rect(r): return f'CGRect(x: {num(r[0], 4)}, y: {num(r[1], 4)}, width: {num(r[2], 4)}, height: {num(r[3], 4)})'


def effect(e):
    (kind, p), = e.items()
    if kind == 'bloom': return f'.bloom(sigma: {num(p["sigma"])}, intensity: {num(p["intensity"])})'
    if kind == 'exposure': return f'.exposure(ev: {num(p["ev"])})'
    if kind == 'gaussianBlur': return f'.gaussianBlur(sigma: {num(p["sigma"])})'
    if kind == 'bokehDisc': return f'.bokehDisc(radius: {num(p["radius"])}, ringAmount: {num(p["ringAmount"])}, ringSize: {num(p["ringSize"])})'
    if kind == 'tiltShift':
        return (f'.tiltShift(TiltShiftToken(kind: .{p["kind"]}, center: {point(p["center"])}, focusSize: {num(p["focusSize"])}, '
                f'angle: {num(p["angle"])}, transition: {num(p["transition"])}, maxSigma: {num(p["maxSigma"])}))')
    raise ValueError(kind)


def array(items, indent):
    if not items: return '[]'
    pad = ' ' * indent
    return '[\n' + ',\n'.join(pad + '    ' + item for item in items) + '\n' + pad + ']'


def styled(layer, indent):
    pad = ' ' * (indent + 4)
    shadows = [f'ShadowToken(color: {rgba(s["color"])}, opacity: {num(s["opacity"])}, sigma: {num(s["sigma"])})' for s in layer['shadows']]
    return ('StyledLayerToken(\n'
            f'{pad}shape: .{layer["shape"]},\n'
            f'{pad}color: {rgba(layer["color"])},\n'
            f'{pad}blend: {BLEND[layer["blend"]]},\n'
            f'{pad}opacity: {num(layer["opacity"])},\n'
            f'{pad}effects: {array([effect(e) for e in layer["effects"]], indent + 4)},\n'
            f'{pad}shadows: {array(shadows, indent + 4)}\n'
            f'{" " * indent})')


def vectors(rows, indent):
    return array(['SIMD3<Double>(%s, %s, %s)' % tuple(num(v, 5) for v in row) for row in rows], indent)


def dial_kind(kind, indent):
    pad = ' ' * (indent + 4)
    return ('LensDialTrackToken.ElementKind(\n'
            f'{pad}restAngleLeft: {num(kind["restAngles"]["left"])},\n'
            f'{pad}restAngleCenter: {num(kind["restAngles"]["center"])},\n'
            f'{pad}restAngleRight: {num(kind["restAngles"]["right"])},\n'
            f'{pad}restCenter: {point(kind["restCenter"])},\n'
            f'{pad}baseInset: {num(kind["baseInset"])},\n'
            f'{pad}insetGrowthLeft: {num(kind["insetGrowthLeft"])},\n'
            f'{pad}insetGrowthRight: {num(kind["insetGrowthRight"])}\n'
            f'{" " * indent})')


def style_sheet_swift(spec: dict) -> str:
    r = spec['recipes']
    frosted, dome, shutter, leak, gallery, dial = r['frostedPanels'], r['lensDialLight'], r['shutter'], r['shutter']['lightLeak'], r['galleryThumbnail'], r['lensDial']
    spot = dome['spotlight']
    clips = [f'ClipShape(shape: .{c["shape"]}, alpha: {num(c["alpha"])})' for c in frosted['clipShapes']]
    scrims = [f'ScrimRecipe(mask: .{s["mask"]}, color: {rgba(s["color"])}, opacity: {num(s["opacity"])}, opaqueEdge: .{s["opaqueEdge"]}, smoothness: {num(s["smoothness"])})'
              for s in r['scrims']]
    glass = [f'GlassControlRecipe(name: .{g["name"]}, layers: {array([styled(l, 12) for l in g["layers"]], 8)})' for g in r['glass']]
    edge_rows = [', '.join(num(v, 4) for v in dial['edgeRadius'][i:i + 8]) for i in range(0, len(dial['edgeRadius']), 8)]
    edge_literal = '[\n' + ',\n'.join('            ' + row for row in edge_rows) + '\n        ]'
    return f'''{HEADER}// Unidades: puntos de diseño sobre un lienzo de {num(spec["canvas"]["width"])} × {num(spec["canvas"]["height"])}, origen arriba-izquierda, y hacia abajo.
// Colores y efectos operan sobre sRGB codificado (gamma), igual que el documento de Pixelmator.
import CoreGraphics

nonisolated enum CameraStyleSheet {{
    static let canvasSize = CGSize(width: {num(spec["canvas"]["width"])}, height: {num(spec["canvas"]["height"])})

    /// Colocación de la foto de la capa 68: más ancha que el lienzo, como en el documento.
    static let referencePhotoFrame = {rect(r["referencePhotoFrame"])}

    static let frostedPanels = FrostedPanelsRecipe(
        sourceSigma: {num(frosted["source"]["sigma"])},
        sourceExposureEV: {num(frosted["source"]["exposureEV"], 10)},
        opaqueBlackShapes: [{", ".join("." + t for t in frosted["opaqueBlackShapes"])}],
        clipShapes: {array(clips, 8)}
    )

    static let lensDialLight = LensDialLightRecipe(
        mask: .{dome["mask"]},
        sigma: {num(dome["sigma"])},
        exposureEV: {num(dome["exposureEV"], 10)},
        spotlight: SpotlightToken(
            light: SIMD3<Double>({", ".join(num(v, 4) for v in spot["light"])}),
            target: SIMD3<Double>({", ".join(num(v, 4) for v in spot["target"])}),
            concentration: {num(spot["concentration"])},
            gain: {num(spot["gain"])}
        )
    )

    static let scrims: [ScrimRecipe] = {array(scrims, 4)}

    static let shutter = ShutterRecipe(
        layers: {array([styled(l, 12) for l in shutter["layers"]], 8)},
        clippedEffects: ClippedEffectsToken(
            clipShape: .{shutter["clippedEffects"]["clipShape"]},
            effects: {array([effect(e) for e in shutter["clippedEffects"]["effects"]], 12)}
        ),
        luminosityVeil: {styled(shutter["luminosityVeil"], 8)},
        lightLeak: LightLeakToken(
            mask: .{leak["mask"]},
            center: {point(leak["center"])},
            radiusStart: {num(leak["radiusStart"])},
            radiusStep: {num(leak["radiusStep"])},
            base: {vectors(leak["base"], 12)},
            hotspot: {vectors(leak["hotspot"], 12)},
            hotspotAngle: {num(leak["hotspotAngle"], 8)},
            hotspotKappa: {num(leak["hotspotKappa"])}
        )
    )

    static let glassControls: [GlassControlRecipe] = {array(glass, 4)}

    static let galleryThumbnail = GalleryThumbnailToken(
        mask: .{gallery["mask"]},
        maskDensity: {num(gallery["maskDensity"], 10)},
        frame: {rect(gallery["frame"])}
    )

    static let icons: [StyledLayerToken] = {array([styled(l, 8) for l in r["icons"]], 4)}

    static let lensLabels: [StyledLayerToken] = {array([styled(l, 8) for l in r["lensLabels"]], 4)}

    static let lensDialTrack = LensDialTrackToken(
        pivot: {point(dial["pivot"])},
        edgeAngleStart: {num(dial["edgeAngleStart"])},
        edgeAngleStep: {num(dial["edgeAngleStep"])},
        edgeRadius: {edge_literal},
        detentDegrees: {num(dial["detentDegrees"])},
        elementRange: {dial["elementRange"]},
        tick: {dial_kind(dial["tick"], 8)},
        label: {dial_kind(dial["label"], 8)}
    )
}}
'''


def path_data(commands):
    return ' '.join(c[0] if c[0] == 'Z' else c[0] + ' ' + ' '.join(num(v, 4) for v in c[1:]) for c in commands)


def native_glyph(glyph):
    if 'symbol' in glyph:
        g = glyph['symbol']
        return f'.symbol(name: "{g["name"]}", weight: .{g["weight"]}, quarterTurnsClockwise: {g["quarterTurnsClockwise"]})'
    g = glyph['text']
    return f'.text("{g["text"]}", weight: .{g["weight"]}, width: .{g["width"]})'


def shape_paths_swift(spec: dict) -> str:
    entries = []
    for s in spec['shapes']:
        kind = '.fill' if s['kind'] == 'fill' else f'.stroke(width: {num(s["strokeWidth"])}, lineCap: .round)'
        glyph = f',\n            nativeGlyph: {native_glyph(s["glyph"])}' if 'glyph' in s else ''
        entries.append(
            '        ShapeToken(\n'
            f'            tag: .{s["tag"]},\n'
            f'            pixelmatorLayerID: {s["pixelmatorLayerID"]},\n'
            f'            pixelmatorName: {json.dumps(s["pixelmatorName"], ensure_ascii=False)},\n'
            f'            role: {json.dumps(s["role"], ensure_ascii=False)},\n'
            f'            kind: {kind},\n'
            f'            bounds: {rect(s["bounds"])},\n'
            f'            pathData: "{path_data(s["path"])}"{glyph}\n'
            '        )')
    cases = '\n'.join(f'    case {s["tag"]}' for s in spec['shapes'])
    body = ',\n'.join(entries)
    return f'''{HEADER}// Trazados exactos del documento (CGPath decodificado) en puntos absolutos del lienzo, y hacia abajo.
import CoreGraphics

nonisolated enum ShapeTag: String, CaseIterable, Sendable {{
{cases}
}}

nonisolated enum CameraShapes {{
    static let all: [ShapeTag: ShapeToken] = Dictionary(uniqueKeysWithValues: tokens.map {{ ($0.tag, $0) }})

    static subscript(tag: ShapeTag) -> ShapeToken {{
        guard let token = all[tag] else {{ preconditionFailure("Forma sin token: \\(tag)") }}
        return token
    }}

    private static let tokens: [ShapeToken] = [
{body}
    ]
}}
'''


def settings_sheet_swift(spec: dict) -> str:
    sheet = spec['recipes']['settingsSheet']
    panel = sheet['panel']
    grid = lambda values: '[\n' + ',\n'.join('            ' + ', '.join(num(v) for v in values[i:i + panel['columns']])
                                              for i in range(0, len(values), panel['columns'])) + '\n        ]'
    options = [('SettingsOptionRecipe(\n'
                f'            circle: {styled(o["circle"], 12)},\n'
                f'            glyph: {styled(o["glyph"], 12)},\n'
                f'            label: {styled(o["label"], 12)}\n'
                '        )') for o in sheet['options']]
    return f'''{HEADER}// Hoja de ajustes de CámaraMenú.pxd, pasada al lienzo de la app (el documento está a {num(sheet["documentScale"])}×).
import CoreGraphics

nonisolated enum SettingsSheetStyleSheet {{
    /// Equivalente medido del panel: gris = desplazamiento + ganancia · luminancia de lo que hay debajo.
    static let panel = SettingsPanelRecipe(
        shape: .{panel["shape"]},
        columns: {panel["columns"]},
        rows: {panel["rows"]},
        offset: {grid(panel["offset"])},
        gain: {grid(panel["gain"])}
    )

    static let grabber = {styled(sheet["grabber"], 4)}

    /// En orden de lectura, de arriba abajo y de izquierda a derecha.
    static let options: [SettingsOptionRecipe] = {array(options, 4)}
}}
'''


def style_sheet_json(spec: dict, capture_settings: dict) -> str:
    popover = json.loads(json.dumps(capture_settings))
    popover['balloon']['tailPathData'] = path_data(popover['balloon'].pop('tailPath'))
    document = {
        '$schema': 'freyja-camera-style-sheet/v1',
        'source': 'Design/Cámara copia.pxd (Pixelmator Pro 5, plantilla Blank/iPhone UI), Design/CámaraMenú.pxd (hoja de ajustes, a 1,4×) '
                  'y Design/Ajustes.pxd (popover de ajustes de captura, en sus propios puntos y relativo al globo)',
        'units': {'length': 'puntos de diseño', 'canvas': [spec['canvas']['width'], spec['canvas']['height']], 'origin': 'arriba-izquierda, y hacia abajo',
                  'angles': 'tilt-shift: radianes y-up antihorario; selector: grados, positivo hacia la izquierda', 'colors': 'sRGB codificado [0,1]'},
        'calibration': spec['calibration'],
        'shapes': [{k: v for k, v in s.items() if k != 'path'} | {'pathData': path_data(s['path'])} for s in spec['shapes']],
        'recipes': spec['recipes'],
        'captureSettings': popover,
    }
    return json.dumps(document, ensure_ascii=False, indent=2) + '\n'


def reference_values_swift(samples: dict) -> str:
    def sample_rows(rows, formatter):
        return array([formatter(row) for row in rows], 8)
    points = sample_rows(samples['points'], lambda p: (
        f'ReferenceSample(point: {point(p["point"])}, spotlightGain: {num(p["spotlightGain"], 9)}, '
        f'leakTint: SIMD3<Double>({", ".join(num(v, 9) for v in p["leakTint"])}), scrimBottomAlpha: {num(p["scrimBottomAlpha"], 9)}, '
        f'scrimTopAlpha: {num(p["scrimTopAlpha"], 9)}, pillRadialTiltShift: {num(p["pillRadialTiltShift"], 9)}, '
        f'buttonLinearTiltShift: {num(p["buttonLinearTiltShift"], 9)}, settingsPanelOffset: {num(p["settingsPanelOffset"], 9)}, '
        f'settingsPanelGain: {num(p["settingsPanelGain"], 9)})'))
    dial = sample_rows(samples['dial'], lambda d: (
        f'ReferenceDialSample(rotationDegrees: {num(d["rotation"])}, index: {d["index"]}, tickCenter: {point(d["tick"])}, labelCenter: {point(d["label"])})'))
    return f'''{HEADER}// Valores calculados por el renderer de referencia en Python (Tools/design-import/calibration/reference.py).
import CoreGraphics

struct ReferenceSample {{
    let point: CGPoint
    let spotlightGain: Double
    let leakTint: SIMD3<Double>
    let scrimBottomAlpha: Double
    let scrimTopAlpha: Double
    let pillRadialTiltShift: Double
    let buttonLinearTiltShift: Double
    let settingsPanelOffset: Double
    let settingsPanelGain: Double
}}

struct ReferenceDialSample {{
    let rotationDegrees: Double
    let index: Int
    let tickCenter: CGPoint
    let labelCenter: CGPoint
}}

enum ReferenceValues {{
    static let samples: [ReferenceSample] = {points}

    static let dialSamples: [ReferenceDialSample] = {dial}
}}
'''


def capture_settings_swift(spec: dict) -> str:
    def size(s): return f'CGSize(width: {num(s[0], 4)}, height: {num(s[1], 4)})'

    def text(t, indent):
        pad = ' ' * indent
        return (f'PopoverTextToken(\n{pad}    frame: {rect(t["frame"])},\n{pad}    size: {num(t["size"], 4)},\n'
                f'{pad}    weight: .{t["weight"]},\n{pad}    tracking: {num(t["tracking"], 4)},\n{pad}    gray: {num(t["gray"])},\n'
                f'{pad}    opacity: {num(t["opacity"])},\n{pad}    alignment: .{t["alignment"]}\n{pad})')

    b, c = spec['balloon'], spec['compression']
    rows = [('CaptureSettingsRowToken(\n'
             f'            label: {text(r["label"], 12)},\n'
             f'            value: {text(r["value"], 12)},\n'
             f'            chevron: {rect(r["chevron"])},\n'
             f'            chevronGray: {num(r["chevronGray"])}\n'
             '        )') for r in spec['rows']]
    fractions = ', '.join(num(f) for f in c['tickFractions'])
    return f'''// GENERADO por Tools/design-import/generate.py desde Design/{spec["document"]}. No editar: regenerar.
// Popover «Ajustes de captura» en puntos del documento, relativos a la esquina superior izquierda del globo (y hacia abajo).
import CoreGraphics

nonisolated enum CaptureSettingsStyleSheet {{
    static let balloon = CaptureSettingsBalloonToken(
        size: {size(b["size"])},
        cornerRadius: {num(b["cornerRadius"], 4)},
        centerGray: {num(b["centerGray"])},
        edgeGray: {num(b["edgeGray"])},
        tailGray: {num(b["tailGray"])},
        fillOpacity: {num(b["fillOpacity"])},
        tailPathData: "{path_data(b["tailPath"])}",
        tailTip: {point(b["tailTip"])},
        tailBaseWidth: {num(b["tailBaseWidth"], 4)},
        haloOpacity: {num(b["haloOpacity"])},
        haloSigma: {num(b["haloSigma"], 4)}
    )

    static let title = {text(spec["title"], 4)}

    /// Formato, contenedor y opción extra, de arriba abajo.
    static let rows: [CaptureSettingsRowToken] = {array(rows, 4)}

    static let compression = CaptureSettingsSliderToken(
        title: {text(c["title"], 8)},
        value: {text(c["value"], 8)},
        track: {rect(c["track"])},
        trackCornerRadius: {num(c["trackCornerRadius"], 4)},
        trackGray: {num(c["trackGray"])},
        fillGray: {num(c["fillGray"])},
        thumbSize: {size(c["thumbSize"])},
        thumbCornerRadius: {num(c["thumbCornerRadius"], 4)},
        thumbGray: {num(c["thumbGray"])},
        tickFractions: [{fractions}],
        tickCenterY: {num(c["tickCenterY"], 4)},
        tickDiameter: {num(c["tickDiameter"], 4)},
        tickGray: {num(c["tickGray"])},
        tickOpacity: {num(c["tickOpacity"])},
        disabledOpacity: {num(c["disabledOpacity"])}
    )
}}
'''
