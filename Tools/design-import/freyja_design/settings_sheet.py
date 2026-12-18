"""Hoja de ajustes desde Design/CámaraMenú.pxd: panel, asa y la cuadrícula de 3 × 3 opciones «LIVE».

El documento del menú es la pantalla de cámara a 1,4× (1008 × 2184 pt) aplanada en una foto, con la hoja encima.
Todas las longitudes se pasan al lienzo de la app (720 × 1560) dividiendo por esa escala.
"""
from __future__ import annotations

import json

from .geometry import bounds, path_commands
from .pxd import PxdDocument
from .recipe import BLEND, DATA, SpecBuilder

# (etiqueta, id de capa, nombre esperado, papel)
PANEL = ('settingsSheet', 66, 'Rectángulo redondeado copia 5', 'Hoja de ajustes: contorno del panel')
GRABBER = ('settingsGrabber', 1, 'Rectángulo redondeado', 'Hoja de ajustes: asa')
# Por opción, en orden de lectura: círculo (overlay negro), glifo y texto
OPTIONS = [
    (63, 53, 6), (60, 52, 7), (57, 51, 5),
    (40, 30, 25), (37, 29, 26), (34, 28, 24),
    (21, 11, 44), (18, 10, 45), (15, 9, 43),
]
CIRCLE_NAME, GLYPH_NAME, LABEL_NAME = 'Círculo copia 5', '\U00100c17', 'Live'
RASTER_SCREEN = 79
# Capas que no se trasladan, con el motivo:
#  · «Círculo copia 6» (screen al 45 % de negro): screen con negro deja el fondo igual, sea cual sea su alfa.
#  · 47–49: segunda copia de los textos de la fila central; se trata como un duplicado accidental.
#  · Los grupos de cada fila están en luz suave, pero el render muestra glifos a 0,957 y círculos a 0:
#    Pixelmator no aplica la fusión del grupo sobre esas capas, así que se componen en normal.
LENGTH_KEYS = {'sigma', 'focusSize', 'maxSigma', 'radius', 'strokeWidth'}


def load_panel_model() -> dict:
    return {k: v for k, v in json.loads((DATA / 'settings_sheet_panel.json').read_text()).items() if not k.startswith('_')}


def load_native_glyphs() -> dict:
    data = json.loads((DATA / 'native_glyphs.json').read_text())
    return {'symbols': data['symbols'], 'texts': {k: v for k, v in data['texts'].items() if not k.startswith('_')}}


class SettingsSheetBuilder(SpecBuilder):
    def __init__(self, document: PxdDocument, app_canvas: tuple[float, float], calibration: dict | None = None,
                 panel_model: dict | None = None):
        self.app_canvas = app_canvas
        super().__init__(document, calibration, light_leak={})
        self.scale = self.canvas[0] / app_canvas[0]
        if abs(self.canvas[1] / app_canvas[1] - self.scale) > 1e-6:
            raise SystemExit(f'CámaraMenú.pxd ({self.canvas}) no es la pantalla de cámara escalada: {app_canvas}')
        self.panel_model = panel_model if panel_model is not None else load_panel_model()

    def _validate(self):
        expected = [PANEL[1:3], GRABBER[1:3], (RASTER_SCREEN, 'Capa de imagen')]
        for circle, glyph, label in OPTIONS:
            expected += [(circle, CIRCLE_NAME), (glyph, None), (label, None)]
        for layer_id, name in expected:
            layer = self.doc.layers.get(layer_id)
            found = None if layer is None else layer.name
            if found is None or (name is not None and found != name):
                raise SystemExit(f'La capa {layer_id} de CámaraMenú.pxd ya no es «{name}»: {found}. Revisa settings_sheet.py.')
        for _, glyph, label in OPTIONS:
            if not self.doc.layers[glyph].name.startswith(GLYPH_NAME) or not self.doc.layers[label].name.startswith(LABEL_NAME):
                raise SystemExit(f'Las capas {glyph}/{label} ya no son el glifo y el texto de una opción.')

    # ---------- escala al lienzo de la app ----------
    def scale_lengths(self, value, key=None):
        if isinstance(value, dict):
            return {k: self.scale_lengths(v, k) for k, v in value.items()}
        if isinstance(value, list):
            if key == 'center':
                return [round(v / self.scale, 4) for v in value]
            return [self.scale_lengths(v) for v in value]
        if key in LENGTH_KEYS:
            return round(value / self.scale, 6)
        return value

    def shape(self, tag, layer_id, role):
        commands = [c if c[0] == 'Z' else [c[0]] + [round(v / self.scale, 4) for v in c[1:]]
                    for c in path_commands(self.doc.layers[layer_id], self.canvas[1])]
        return {'tag': tag, 'pixelmatorLayerID': layer_id, 'pixelmatorName': self.props(layer_id)['name'], 'role': role,
                'kind': 'fill', 'bounds': bounds(commands), 'path': commands, 'document': 'CámaraMenú.pxd'}

    def layer_token(self, tag, layer_id):
        p = self.props(layer_id)
        fill = self.styles(layer_id)['f'][0][1]
        # La fusión y la opacidad del relleno se suman a las de la capa: el asa es blanca en screen al 60 %
        blend = 'screen' if fill.get('B') == 'screen' else BLEND[p['blendMode']]
        return self.scale_lengths({'shape': tag, 'color': self.rgba(fill['c']), 'blend': blend,
                                   'opacity': round(p['opct-nrm'] * fill.get('o', 1), 6),
                                   'effects': self.effect_tokens(layer_id), 'shadows': self.shadow_tokens(layer_id)})

    def effect_tokens(self, layer_id, frame=None):
        # El enfoque de luminancia del asa (radio 1) solo afila un borde liso; se omite y se mide su efecto en el informe
        saved = self.props(layer_id).get('effects', [])
        self.props(layer_id)['effects'] = [e for e in saved if e['type'] != 'PTSharpenLuminance']
        try:
            return super().effect_tokens(layer_id, frame)
        finally:
            self.props(layer_id)['effects'] = saved

    def build(self) -> dict:
        glyphs = load_native_glyphs()
        shapes = [self.shape(PANEL[0], PANEL[1], PANEL[3]), self.shape(GRABBER[0], GRABBER[1], GRABBER[3])]
        options = []
        for index, (circle, glyph, label) in enumerate(OPTIONS):
            tags = (f'settingsOption{index}Circle', f'settingsOption{index}Glyph', f'settingsOption{index}Label')
            shapes += [self.shape(tags[0], circle, f'Opción {index + 1}: círculo negro en overlay'),
                       self.shape(tags[1], glyph, f'Opción {index + 1}: glifo (SF Symbols U+100C17)'),
                       self.shape(tags[2], label, f'Opción {index + 1}: texto «LIVE»')]
            shapes[-2]['glyph'] = {'symbol': glyphs['symbols']['settingsOptionGlyph']}
            shapes[-1]['glyph'] = {'text': glyphs['texts']['settingsOptionLabel']}
            options.append({'circle': self.layer_token(tags[0], circle), 'glyph': self.layer_token(tags[1], glyph),
                            'label': self.layer_token(tags[2], label)})
        return {
            'shapes': shapes,
            'recipe': {
                'documentScale': round(self.scale, 6),
                'panel': {'shape': PANEL[0], **self.panel_model},
                'grabber': self.layer_token(GRABBER[0], GRABBER[1]),
                'options': options,
            },
        }
