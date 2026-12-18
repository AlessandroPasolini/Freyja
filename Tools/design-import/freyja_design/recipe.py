"""Hoja de estilos completa a partir del documento + calibración: formas etiquetadas, recetas y pista del selector de lente."""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np

from .geometry import bounds, flatten, path_commands, ray_distance_to_outline
from .pxd import PxdDocument

DATA = Path(__file__).parent / 'data'
BLEND = {'norm': 'normal', 'scrn': 'screen', 'over': 'overlay', 'lum': 'luminosity'}

# (etiqueta, id de capa en el .pxd, nombre esperado, papel, tipo)
SHAPES = [
    ('frostedBarTop', 65, 'Rectángulo copia', 'Barra superior: base negra opaca bajo el cristal', 'fill'),
    ('frostedBarBottom', 66, 'Rectángulo copia 2', 'Barra inferior: base negra opaca bajo el cristal', 'fill'),
    ('lensDialDome', 67, 'Círculo copia', 'Cúpula del selector: base negra (fusión luminosidad con negro = negro)', 'fill'),
    ('frostedBarTopClip', 61, 'Rectángulo copia', 'Barra superior: alfa que recorta el cristal esmerilado', 'fill'),
    ('frostedBarBottomClip', 62, 'Rectángulo', 'Barra inferior: alfa que recorta el cristal esmerilado', 'fill'),
    ('lensDialDomeClip', 63, 'Círculo', 'Cúpula: alfa que recorta el cristal esmerilado', 'fill'),
    ('lensDialDomeLightMask', 56, 'Círculo copia 2', 'Cúpula: máscara de la luz (desenfoque + exposición + foco)', 'fill'),
    ('scrimTop', 52, 'Rectángulo', 'Velo degradado superior', 'fill'),
    ('scrimBottom', 54, 'Rectángulo', 'Velo degradado inferior', 'fill'),
    ('shutterCore', 49, 'Círculo copia', 'Obturador: núcleo blanco opaco', 'fill'),
    ('shutterSoftCore', 48, 'Círculo copia 4', 'Obturador: núcleo blanco desenfocado', 'fill'),
    ('shutterBokehHalo', 47, 'Círculo copia 2', 'Obturador: halo bokeh (disco con anillo)', 'fill'),
    ('shutterRim', 46, 'Círculo', 'Obturador: aro translúcido y recorte de sus efectos', 'fill'),
    ('shutterLuminosityVeil', 44, 'Círculo copia', 'Obturador: velo de luminosidad', 'fill'),
    ('shutterLeakMask', 13, 'Óvalo', 'Obturador: máscara del light leak', 'fill'),
    ('glassPillBase', 42, 'Rectángulo copia', 'Píldora de zoom: base overlay', 'fill'),
    ('glassPillHighlight', 41, 'Rectángulo copia 2', 'Píldora de zoom: brillo screen', 'fill'),
    ('glassButtonLeftBase', 33, 'Círculo copia 5', 'Botón de modos: base overlay', 'fill'),
    ('glassButtonLeftHighlight', 32, 'Círculo copia 6', 'Botón de modos: brillo screen', 'fill'),
    ('glassButtonRightBase', 36, 'Círculo copia 4', 'Botón de ajustes: base overlay', 'fill'),
    ('glassButtonRightHighlight', 35, 'Círculo copia 5', 'Botón de ajustes: brillo screen', 'fill'),
    ('glassButtonSwitchBase', 39, 'Círculo copia 3', 'Botón cambiar cámara: base overlay', 'fill'),
    ('glassButtonSwitchHighlight', 38, 'Círculo copia 4', 'Botón cambiar cámara: brillo screen', 'fill'),
    ('galleryBase', 30, 'Círculo copia 6', 'Galería: base overlay', 'fill'),
    ('galleryTint', 29, 'Círculo copia 5', 'Galería: tinte screen', 'fill'),
    ('galleryInnerHighlight', 28, 'Círculo copia 7', 'Galería: brillo interior screen', 'fill'),
    ('galleryAvatarMask', 27, 'Círculo copia 8', 'Galería: máscara circular de la miniatura', 'fill'),
    ('iconFilters', 19, '\U00100bee', 'Icono filtros (SF Symbols U+100BEE)', 'fill'),
    ('iconGrid', 18, '\U00100b8c', 'Icono cuadrícula (SF Symbols U+100B8C)', 'fill'),
    ('iconAspectRatio', 17, '\U00100796', 'Icono formato (SF Symbols U+100796)', 'fill'),
    ('iconFlash', 16, '\U001002e5', 'Icono flash (SF Symbols U+1002E5)', 'fill'),
    ('iconLivePhoto', 15, '\U00100421', 'Icono Live Photo (SF Symbols U+100421)', 'fill'),
    ('iconCameraModes', 20, '\U00101141', 'Icono modos de cámara (SF Symbols U+101141)', 'fill'),
    ('iconSwitchCamera', 21, '\U001002af', 'Icono cambiar cámara (SF Symbols U+1002AF)', 'fill'),
    ('iconSettings', 22, '\U00100c17', 'Icono ajustes (SF Symbols U+100C17)', 'fill'),
    ('lensTickLeft', 3, 'Trazado', 'Marca del selector, posición izquierda', 'stroke'),
    ('lensTickCenter', 9, 'Trazado', 'Marca del selector, posición central', 'stroke'),
    ('lensTickRight', 6, 'Trazado', 'Marca del selector, posición derecha', 'stroke'),
    ('lensLabelLeft', 4, '26 mm', 'Texto "26 mm" izquierdo (glifos en trazado)', 'fill'),
    ('lensLabelCenter', 10, '26 mm', 'Texto "26 mm" central (glifos en trazado)', 'fill'),
    ('lensLabelRight', 7, '26 mm', 'Texto "26 mm" derecho (glifos en trazado)', 'fill'),
]
SHAPE_LAYER = {tag: layer_id for tag, layer_id, *_ in SHAPES}

ICONS = ['iconFilters', 'iconGrid', 'iconAspectRatio', 'iconFlash', 'iconLivePhoto', 'iconCameraModes', 'iconSwitchCamera', 'iconSettings']
GLASS = [('zoomPill', ['glassPillBase', 'glassPillHighlight']),
         ('buttonLeft', ['glassButtonLeftBase', 'glassButtonLeftHighlight']),
         ('buttonRight', ['glassButtonRightBase', 'glassButtonRightHighlight']),
         ('buttonSwitch', ['glassButtonSwitchBase', 'glassButtonSwitchHighlight']),
         ('gallery', ['galleryBase', 'galleryTint', 'galleryInnerHighlight'])]
EFFECTS_LAYER_SHUTTER, EFFECTS_LAYER_FROSTED, RASTER_GALLERY, RASTER_PHOTO = 45, 59, 26, 68
DIAL_DETENT_DEGREES = 30.0
DIAL_ELEMENT_RANGE = 4


def load_calibration() -> dict:
    return {k: v for k, v in json.loads((DATA / 'calibration.json').read_text()).items() if not k.startswith('_')}


def load_light_leak() -> dict:
    return {k: v for k, v in json.loads((DATA / 'light_leak_rigel.json').read_text()).items() if not k.startswith('_')}


class SpecBuilder:
    def __init__(self, document: PxdDocument, calibration: dict | None = None, light_leak: dict | None = None):
        self.doc = document
        self.cal = calibration or load_calibration()
        self.leak = light_leak or load_light_leak()
        self.canvas = document.canvas_points
        self._validate()

    def _validate(self):
        for tag, layer_id, expected, *_ in SHAPES:
            layer = self.doc.layers.get(layer_id)
            if layer is None or layer.name != expected or layer.kind != 'shape':
                found = None if layer is None else (layer.name, layer.kind)
                raise SystemExit(f'La capa {layer_id} ({tag}) ya no es «{expected}»: {found}. Revisa SHAPES en recipe.py.')

    # ---------- utilidades ----------
    def props(self, layer_id): return self.doc.layers[layer_id].props
    def styles(self, layer_id): return self.props(layer_id)['styles-data'][1]
    @staticmethod
    def rgba(color): return [round(v, 6) for v in color[1]['c']]

    def frame_yup(self, layer_id):
        p = self.props(layer_id)
        w, h = p['size'][0] * p['scale'][0], p['size'][1] * p['scale'][1]
        return p['position'][0] - w / 2, p['position'][1] - h / 2, w, h

    def normalized_to_design(self, nx, ny, frame):
        x0, y0, w, h = frame
        return [round(x0 + nx * w, 4), round(self.canvas[1] - (y0 + ny * h), 4)]

    def enabled_effects(self, layer_id):
        return [e for e in self.props(layer_id).get('effects', []) if e['enabled']]

    # ---------- tokens ----------
    def effect_tokens(self, layer_id, frame=None):
        frame = frame or self.frame_yup(layer_id)
        cal, out = self.cal, []
        for effect in self.enabled_effects(layer_id):
            kind, p = effect['type'], effect['params']
            if kind == 'PTBloom':
                out.append({'bloom': {'sigma': round(p['inputRadius'] * cal['bloomSigmaPerRadius'], 4), 'intensity': round(p['inputIntensity'], 6)}})
            elif kind in ('PTLinearTiltShiftFilter', 'PTRadialTiltShiftFilter'):
                nx, ny, size, angle = p['inputCircleWithAngle']
                out.append({'tiltShift': {
                    'kind': 'linear' if kind == 'PTLinearTiltShiftFilter' else 'radial',
                    'center': self.normalized_to_design(nx, ny, frame),
                    'focusSize': round(size * cal['tiltShiftFocusPerStoredSize'], 4),
                    'angle': round(angle, 6),
                    'transition': round(p['inputTransition'], 6),
                    'maxSigma': round(p['inputRadius'] * cal['tiltShiftSigmaPerRadius'], 4)}})
            elif kind == 'PTExposureAdjustment':
                out.append({'exposure': {'ev': round(p['inputEV'], 6)}})
            elif kind == 'PTGaussianBlur':
                if p['inputRadius'] > 0:
                    out.append({'gaussianBlur': {'sigma': round(p['inputRadius'] * cal['gaussianSigmaPerRadius'], 4)}})
            elif kind == 'PTBokehBlur':
                out.append({'bokehDisc': {'radius': round(p['inputRadius'] * cal['bokehDiscRadiusPerRadius'], 4),
                                          'ringAmount': round(p['inputRingAmount'], 6), 'ringSize': round(p['inputRingSize'], 6)}})
            else:
                raise NotImplementedError(f'Efecto sin equivalencia: {kind} en la capa {layer_id}')
        return out

    def shadow_tokens(self, layer_id):
        out = []
        for shadow in self.styles(layer_id).get('S', []):
            s = shadow[1]
            if s.get('E') and s.get('V', 1):
                out.append({'color': self.rgba(s['c']), 'opacity': round(s['o'], 6), 'sigma': round(s['b'] * self.cal['shadowSigmaPerBlur'], 4)})
        return out

    def styled_layer(self, tag, kind='fill'):
        layer_id = SHAPE_LAYER[tag]
        p = self.props(layer_id)
        source = self.styles(layer_id)['s' if kind == 'stroke' else 'f'][0][1]
        return {'shape': tag, 'color': self.rgba(source['c']), 'blend': BLEND[p['blendMode']], 'opacity': round(p['opct-nrm'], 6),
                'effects': self.effect_tokens(layer_id), 'shadows': self.shadow_tokens(layer_id)}

    def shape_entry(self, tag, layer_id, role, kind):
        commands = path_commands(self.doc.layers[layer_id], self.canvas[1])
        entry = {'tag': tag, 'pixelmatorLayerID': layer_id, 'pixelmatorName': self.props(layer_id)['name'], 'role': role,
                 'kind': kind, 'bounds': bounds(commands), 'path': commands}
        if kind == 'stroke':
            stroke = self.styles(layer_id)['s'][0][1]
            entry['strokeWidth'] = round(stroke['W'] * self.cal['strokeWidthPerStoredWidth'], 6)
            entry['lineCap'] = 'round'
        return entry

    # ---------- selector de lente ----------
    def lens_dial(self, shapes_by_tag):
        """Pista del selector: las marcas y textos son radiales respecto a un pivote y siguen el contorno de la cúpula
        con un margen que crece con sin²(φ). El modelo pasa exactamente por las posiciones de reposo del diseño."""
        def center(tag):
            x, y = self.props(SHAPE_LAYER[tag])['position']
            return np.array([x, self.canvas[1] - y])

        def axis_intersection_y(tag, rotation_degrees):
            # Eje de la marca: dirección radial girada; se corta con el eje vertical de la marca central
            origin = center(tag)
            angle = math.radians(rotation_degrees)
            direction = np.array([-math.sin(angle), -math.cos(angle)])
            t = (center('lensTickCenter')[0] - origin[0]) / direction[0]
            return origin[1] + t * direction[1]

        pivot = np.array([center('lensTickCenter')[0],
                          (axis_intersection_y('lensTickLeft', 30) + axis_intersection_y('lensTickRight', -30)) / 2])
        outline = flatten(shapes_by_tag['lensDialDomeClip']['path'])
        outline = outline[outline[:, 1] < outline[:, 1].max() - 0.01]
        step = 0.5
        angles = np.arange(-60, 60 + step / 2, step)
        edge = np.array([ray_distance_to_outline(outline, pivot, math.radians(a)) for a in angles])
        # Fuera de la cúpula el rayo no corta el arco: se prolonga el último radio (allí los elementos ya están ocultos)
        finite = np.isfinite(edge)
        edge = np.interp(angles, angles[finite], edge[finite])

        def edge_at(angle_degrees):
            return float(np.interp(angle_degrees, angles, edge))

        def polar(tag):
            v = center(tag) - pivot
            return math.degrees(math.atan2(-v[0], -v[1])), float(np.hypot(*v))

        kinds = {}
        for kind, prefix in (('tick', 'lensTick'), ('label', 'lensLabel')):
            rest = {side: polar(prefix + side) for side in ('Left', 'Center', 'Right')}
            base_inset = edge_at(rest['Center'][0]) - rest['Center'][1]

            def side_coefficient(side):
                angle, radius = rest[side]
                return (edge_at(angle) - radius - base_inset) / math.sin(math.radians(angle)) ** 2

            kinds[kind] = {'restAngles': {side.lower(): round(rest[side][0], 6) for side in rest},
                           'restCenter': [round(v, 4) for v in center(prefix + 'Center')],
                           'baseInset': round(base_inset, 6),
                           'insetGrowthLeft': round(side_coefficient('Left'), 6),
                           'insetGrowthRight': round(side_coefficient('Right'), 6)}
        return {'pivot': [round(v, 4) for v in pivot], 'edgeAngleStart': float(angles[0]), 'edgeAngleStep': step,
                'edgeRadius': [round(r, 4) for r in edge], 'detentDegrees': DIAL_DETENT_DEGREES,
                'elementRange': DIAL_ELEMENT_RANGE, 'tick': kinds['tick'], 'label': kinds['label']}

    # ---------- documento completo ----------
    def build(self) -> dict:
        cal = self.cal
        shapes = [self.shape_entry(tag, layer_id, role, kind) for tag, layer_id, _, role, kind in SHAPES]
        by_tag = {s['tag']: s for s in shapes}
        for tag, symbol in json.loads((DATA / 'native_glyphs.json').read_text())['symbols'].items():
            if tag in by_tag:
                codepoint = chr(int(symbol['codepoint'][2:], 16))
                if not by_tag[tag]['pixelmatorName'].startswith(codepoint):
                    raise SystemExit(f'{tag} ya no es el glifo {symbol["codepoint"]}: revisa data/native_glyphs.json')
                by_tag[tag]['glyph'] = {'symbol': symbol}
        canvas_frame = (0.0, 0.0, self.canvas[0], self.canvas[1])
        photo = self.props(RASTER_PHOTO)
        photo_frame = [photo['position'][0] - photo['size'][0] / 2, self.canvas[1] - photo['position'][1] - photo['size'][1] / 2,
                       photo['size'][0], photo['size'][1]]
        gallery = self.props(RASTER_GALLERY)
        gallery_frame = [gallery['position'][0] - gallery['size'][0] / 2, self.canvas[1] - gallery['position'][1] - gallery['size'][1] / 2,
                         gallery['size'][0], gallery['size'][1]]
        frosted_exposure = next(e['params']['inputEV'] for e in self.enabled_effects(EFFECTS_LAYER_FROSTED) if e['type'] == 'PTExposureAdjustment')
        dome_exposure = next(e['params']['inputEV'] for e in self.enabled_effects(55) if e['type'] == 'PTExposureAdjustment')
        recipes = {
            'referencePhotoFrame': [round(v, 4) for v in photo_frame],
            'frostedPanels': {
                'source': {'sigma': cal['frostedSigma'], 'exposureEV': frosted_exposure},
                'opaqueBlackShapes': ['frostedBarTop', 'frostedBarBottom', 'lensDialDome'],
                'clipShapes': [{'shape': tag, 'alpha': round(self.props(SHAPE_LAYER[tag])['opct-nrm'], 6)}
                               for tag in ('frostedBarTopClip', 'frostedBarBottomClip', 'lensDialDomeClip')],
            },
            'lensDialLight': {'mask': 'lensDialDomeLightMask', 'sigma': cal['domeSigma'], 'exposureEV': dome_exposure, 'spotlight': cal['spotlight']},
            'scrims': [
                {'mask': 'scrimBottom', 'color': [0, 0, 0, 1], 'opacity': round(self.props(54)['opct-nrm'], 6), 'opaqueEdge': 'top', 'smoothness': cal['gradientSmoothness']},
                {'mask': 'scrimTop', 'color': [0, 0, 0, 1], 'opacity': round(self.props(52)['opct-nrm'], 6), 'opaqueEdge': 'bottom', 'smoothness': cal['gradientSmoothness']},
            ],
            'shutter': {
                'layers': [self.styled_layer(t) for t in ('shutterCore', 'shutterSoftCore', 'shutterBokehHalo', 'shutterRim')],
                'clippedEffects': {'clipShape': 'shutterRim', 'effects': self.effect_tokens(EFFECTS_LAYER_SHUTTER, canvas_frame)},
                'luminosityVeil': self.styled_layer('shutterLuminosityVeil'),
                'lightLeak': {'mask': 'shutterLeakMask', 'center': self.normalized_to_design(0.5, 0.5, self.frame_yup(SHAPE_LAYER['shutterLeakMask'])),
                              **self.leak, 'pixelmatorPreset': 'LightLeakRigel'},
            },
            'glass': [{'name': name, 'layers': [self.styled_layer(t) for t in tags]} for name, tags in GLASS],
            'galleryThumbnail': {'mask': 'galleryAvatarMask', 'maskDensity': self.props(27)['maskDensity'], 'frame': [round(v, 4) for v in gallery_frame]},
            'icons': [self.styled_layer(t) for t in ICONS],
            'lensLabels': [self.styled_layer('lensTick' + s, kind='stroke') for s in ('Left', 'Center', 'Right')] +
                          [self.styled_layer('lensLabel' + s) for s in ('Left', 'Center', 'Right')],
            'lensDial': self.lens_dial(by_tag),
        }
        return {'canvas': {'width': self.canvas[0], 'height': self.canvas[1]}, 'calibration': cal, 'shapes': shapes, 'recipes': recipes}
