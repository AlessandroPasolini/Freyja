"""Popover «Ajustes de captura» desde Design/Ajustes.pxd: globo con cola, título, tres filas con menú y compresión.

Las longitudes quedan en puntos del documento y relativas a la esquina superior izquierda del globo (y hacia abajo):
la app escala el popover entero para que ocupe casi todo el ancho de la pantalla. Los textos visibles no se exportan:
viven en Swift para que se puedan traducir; de aquí salen su caja, su fuente, su color y su opacidad.
"""
from __future__ import annotations

import base64
import json
import plistlib

from .geometry import bounds, path_commands
from .pxd import PxdDocument
from .recipe import load_calibration

# (id de capa, nombre esperado)
BALLOON = (44, 'Rectángulo redondeado')
TAIL = (45, 'Rectángulo copia')
HALO = (41, 'Rectángulo copia 2')
TITLE = (39, 'Ajustes de captura')
# Por fila: texto, valor y flecha del menú
ROWS = [((38, 'Formato'), (37, 'RAW'), (36, 'Rectángulo redondeado')),
        ((33, 'Contenedor'), (32, 'RAW'), (31, 'Rectángulo redondeado')),
        ((28, 'Opción extra'), (27, '?'), (26, 'Rectángulo redondeado'))]
COMPRESSION_GROUP = (3, 'Agrupar copia 2')
COMPRESSION_TITLE = (22, 'Compresión')
COMPRESSION_VALUE = (5, '86%')
SLIDER_THUMB = (19, 'Rectángulo redondeado')
SLIDER_FILL = (20, 'Rectángulo redondeado copia')
SLIDER_TRACK = (21, 'Rectángulo redondeado copia 2')
TICKS_GROUP = (7, 'Agrupar')
TICK_NAME = 'Círculo'
# Pixelmator guarda el tamaño de letra y el espaciado en píxeles a 2×
TEXT_BACKING_SCALE = 2.0
WEIGHTS = {'Regular': 'regular', 'Medium': 'medium', 'Semibold': 'semibold', 'Bold': 'bold', 'Heavy': 'heavy'}
# NSTextAlignment archivado con los valores clásicos de AppKit (0 izquierda, 1 derecha, 4 natural), aunque al
# desarchivarlo en un Mac con Apple silicon se lea con los de iOS (derecha = 2)
ALIGNMENTS = {0: 'leading', 4: 'leading', 1: 'trailing'}


class CaptureSettingsBuilder:
    def __init__(self, document: PxdDocument, calibration: dict | None = None):
        self.doc = document
        self.cal = calibration or load_calibration()
        self.canvas = document.canvas_points
        self._validate()
        balloon = bounds(path_commands(self.doc.layers[BALLOON[0]], self.canvas[1]))
        self.origin = balloon[:2]
        self.balloon_size = balloon[2:]

    def _validate(self):
        expected = [BALLOON, TAIL, HALO, TITLE, COMPRESSION_GROUP, COMPRESSION_TITLE, COMPRESSION_VALUE,
                    SLIDER_THUMB, SLIDER_FILL, SLIDER_TRACK, TICKS_GROUP] + [item for row in ROWS for item in row]
        for layer_id, name in expected:
            layer = self.doc.layers.get(layer_id)
            if layer is None or layer.name != name:
                found = None if layer is None else layer.name
                raise SystemExit(f'La capa {layer_id} de Ajustes.pxd ya no es «{name}»: {found}. Revisa capture_settings.py.')
        if len(self.ticks()) == 0:
            raise SystemExit('Ajustes.pxd ya no tiene las marcas del control de compresión.')

    # ---------- utilidades ----------
    def props(self, layer_id): return self.doc.layers[layer_id].props
    def fill(self, layer_id): return self.props(layer_id)['styles-data'][1]['f'][0][1]
    def gray(self, layer_id): return round(self.fill(layer_id)['c'][1]['c'][0], 6)

    def commands(self, layer_id):
        """Trazado relativo al globo."""
        ox, oy = self.origin
        return [c if c[0] == 'Z' else [c[0]] + [round(v - (ox if i % 2 == 0 else oy), 4) for i, v in enumerate(c[1:])]
                for c in path_commands(self.doc.layers[layer_id], self.canvas[1])]

    def rect(self, layer_id):
        return bounds(self.commands(layer_id))

    @staticmethod
    def corner_radius(commands):
        """Radio de un rectángulo redondeado: la primera curva va de un lado a la esquina."""
        start, curve = commands[0], next(c for c in commands if c[0] == 'C')
        return round(abs(curve[-2] - start[1]), 4)

    def text_box(self, layer_id):
        p = self.props(layer_id)
        w, h = p['size'][0] * p['scale'][0], p['size'][1] * p['scale'][1]
        inset_x, inset_y = p.get('text-insets', [0, 0])
        x = p['position'][0] - w / 2 - self.origin[0] + inset_x
        y = self.canvas[1] - p['position'][1] - h / 2 - self.origin[1] + inset_y
        return [round(x, 4), round(y, 4), round(w - 2 * inset_x, 4), round(h - 2 * inset_y, 4)]

    def text(self, layer_id):
        raw = self.props(layer_id)['text-stringData']
        container = json.loads(raw.decode() if isinstance(raw, bytes) else raw)['versionSpecifiContainer']
        objects = plistlib.loads(base64.b64decode(container['stringNSCodingData']))['$objects']
        style = next(json.loads(o)[1] for o in objects if isinstance(o, bytes) and o.startswith(b'[1,{'))
        color = next(o for o in objects if isinstance(o, dict) and 'NSComponents' in o)
        paragraph = next(o for o in objects if isinstance(o, dict) and 'NSLineHeightMultiple' in o)
        spacing = self._value_for(objects, 'com.pixelmatorteam.textkit.attribute.character-spacing')
        family, _, face = style['n'].partition('-')
        if family != 'SFProText' or face not in WEIGHTS:
            raise SystemExit(f'La capa {layer_id} de Ajustes.pxd usa {style["n"]}: solo se traducen pesos de SF Pro Text.')
        weight = WEIGHTS[face]
        # «b» es negrita aplicada encima del peso. Medido con la tinta del render: sobre Regular da Bold
        # («Ajustes de captura»); sobre Semibold y Bold no cambia nada visible
        if style.get('b') == 1 and weight == 'regular':
            weight = 'bold'
        components = [float(v) for v in color['NSComponents'].split()]
        return {
            'frame': self.text_box(layer_id),
            'size': round(style['s'] / TEXT_BACKING_SCALE, 4),
            'weight': weight,
            'tracking': round(spacing / TEXT_BACKING_SCALE, 4),
            'gray': round(components[0], 6),
            'opacity': round(self.props(layer_id)['opct-nrm'], 6),
            'alignment': ALIGNMENTS[paragraph.get('NSAlignment', 0)],
        }

    @staticmethod
    def _value_for(objects, key):
        """Valor de un atributo en el diccionario archivado (claves y valores por índice)."""
        key_index = objects.index(key)
        attributes = next(o for o in objects if isinstance(o, dict) and 'NS.keys' in o
                          and any(k.data == key_index for k in o['NS.keys']))
        position = [k.data for k in attributes['NS.keys']].index(key_index)
        return objects[attributes['NS.objects'][position].data]

    def ticks(self):
        return sorted((child for child in self.doc.layers[TICKS_GROUP[0]].children if child.name.startswith(TICK_NAME)),
                      key=lambda child: bounds(path_commands(child, self.canvas[1]))[0])

    # ---------- especificación ----------
    def build(self) -> dict:
        balloon_commands = self.commands(BALLOON[0])
        tail = self.commands(TAIL[0])
        # Extremos de cada tramo: los puntos de control del cierre se salen de la base y no cuentan
        tail_points = [c[-2:] for c in tail if c[0] != 'Z']
        tail_tip = max(tail_points, key=lambda p: p[1])
        tail_xs = [p[0] for p in tail_points]
        balloon_fill = self.fill(BALLOON[0])
        stops = balloon_fill['g'][1]['s']
        halo = next(e for e in self.props(HALO[0])['effects'] if e['type'] == 'PTRadialTiltShiftFilter')
        ticks = [bounds(self.commands_of(t)) for t in self.ticks()]
        track = self.rect(SLIDER_TRACK[0])
        thumb_commands = self.commands(SLIDER_THUMB[0])
        return {
            'document': 'Ajustes.pxd',
            'balloon': {
                'size': self.balloon_size,
                'cornerRadius': self.corner_radius(balloon_commands),
                # Degradado radial del centro al borde (radio = medio ancho)
                'centerGray': round(stops[0][1][0][0], 6),
                'edgeGray': round(stops[1][1][0][0], 6),
                'tailGray': self.gray(TAIL[0]),
                # El relleno está en trama al 75 %. Con un relleno blanco o casi blanco, trama al 75 % y normal al
                # 75 % dan lo mismo en el centro y difieren menos de 4/255 en el borde: la app lo compone en normal
                'fillOpacity': round(balloon_fill['o'], 6),
                'tailPath': tail,
                'tailTip': tail_tip,
                'tailBaseWidth': round(max(tail_xs) - min(tail_xs), 4),
                # Luminosidad negra al 35 % con desenfoque de cambio de inclinación: un halo oscuro alrededor del globo
                'haloOpacity': round(self.props(HALO[0])['opct-nrm'], 6),
                'haloSigma': round(halo['params']['inputRadius'] * self.cal['tiltShiftSigmaPerRadius'], 4),
            },
            'title': self.text(TITLE[0]),
            'rows': [{'label': self.text(label[0]), 'value': self.text(value[0]),
                      'chevron': self.rect(chevron[0]), 'chevronGray': self.gray(chevron[0])}
                     for label, value, chevron in ROWS],
            'compression': {
                'title': self.text(COMPRESSION_TITLE[0]),
                'value': self.text(COMPRESSION_VALUE[0]),
                'track': track,
                'trackCornerRadius': self.corner_radius(self.commands(SLIDER_TRACK[0])),
                'trackGray': self.gray(SLIDER_TRACK[0]),
                'fillGray': self.gray(SLIDER_FILL[0]),
                'thumbSize': bounds(thumb_commands)[2:],
                'thumbCornerRadius': self.corner_radius(thumb_commands),
                'thumbGray': self.gray(SLIDER_THUMB[0]),
                # Fracción del carril bajo cada marca, de izquierda a derecha
                'tickFractions': [round((t[0] + t[2] / 2 - track[0]) / track[2], 6) for t in ticks],
                'tickCenterY': round(ticks[0][1] + ticks[0][3] / 2, 4),
                'tickDiameter': ticks[0][2],
                'tickGray': self.gray(self.ticks()[0].id),
                'tickOpacity': round(self.props(TICKS_GROUP[0])['opct-nrm'], 6),
                # El documento guarda la sección apagada: es la opacidad del grupo cuando no se puede comprimir
                'disabledOpacity': round(self.props(COMPRESSION_GROUP[0])['opct-nrm'], 6),
            },
        }

    def commands_of(self, layer):
        return self.commands(layer.id)
