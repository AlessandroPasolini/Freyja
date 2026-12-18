"""Diseño v2 (carpeta «Freyja Pantallas», copiada a Design/v2/): marcos, radios, grises y textos de cada pantalla.

Los documentos v2 miden 1134 × 2457 pt (2268 × 4914 px) y dibujan la misma pantalla que `Cámara copia.pxd` (720 × 1560 pt):
todo se pasa a puntos de diseño de ese lienzo, con origen arriba a la izquierda, para que la app use una sola escala.

Las capas del v2 aún tienen nombres genéricos («Agrupar», «Trazado copia 8»). Aquí se nombran en código a partir de su id:
cada token dice qué capa lee y qué nombre espera, y el generador falla si el documento cambia por debajo.
Los textos visibles no se exportan (viven en Swift para poder traducirlos): de los textos salen caja, tamaño, peso y color.
"""
from __future__ import annotations

import base64
import json
import plistlib
from pathlib import Path

from .geometry import bounds, path_commands
from .pxd import PxdDocument

V1_CANVAS_WIDTH = 720.0
# Pixelmator guarda el tamaño de letra en píxeles a 2×
TEXT_BACKING_SCALE = 2.0
WEIGHTS = {'Regular': 'regular', 'Medium': 'medium', 'Semibold': 'semibold', 'Bold': 'bold', 'Heavy': 'heavy'}

# Por documento: (token, id de capa, nombre esperado, tipo). Tipos:
#   shape  → marco, radio de esquina, color de relleno y opacidad (capa × relleno)
#   glyph  → solo marco y color (textos o símbolos convertidos en trazado)
#   stroke → marco y color de una línea sin relleno
#   text   → caja, tamaño, peso, color y alineación
#   ticks  → hijos de un grupo: posiciones x, y, alto y color del trazo
#   runs   → tamaños y grises de cada tramo de estilo de un texto (título, subtítulo, lista…), en orden
#   bloom  → radio e intensidad del efecto «Bloom» de una capa o grupo
#   circles → hijos de varios grupos («Botón»): marcos de los círculos ordenados por filas
DOCUMENTS: dict[str, tuple[str, list[tuple]]] = {
    'noCamera': ('NoCamera.pxd', [
        ('title', 2, 'Freyja necesita la cámara…', 'text'),
        ('titleRuns', 2, 'Freyja necesita la cámara…', 'runs'),
        ('bloom', 1, 'Texto', 'bloom'),
        ('buttonLabel', 4, 'Abrir Ajustes', 'text'),
        ('button', 5, 'Rectángulo', 'shape'),
    ]),
    'config': ('Configs.pxd', [
        ('title', 3, 'Config', 'glyph'),
        ('backButton', 59, 'Círculo copia 5', 'shape'),
        ('backButtonTint', 58, 'Círculo copia 6', 'shape'),
        ('backGlyph', 57, '􀯶', 'glyph'),
        ('pinButton', 52, 'Círculo copia 5', 'shape'),
        ('leadingButton', 62, 'Círculo copia 5', 'shape'),
        ('trailingButton', 55, 'Círculo copia 5', 'shape'),
        ('wheelTicks', 8, 'Agrupar', 'ticks'),
        ('wheelCenter', 35, 'Trazado', 'glyph'),
        ('segmentedTrack', 48, 'Rectángulo', 'shape'),
        ('segmentedSelection', 44, 'Rectángulo', 'shape'),
        ('segmentedFirstLabel', 5, 'Photo', 'glyph'),
        ('segmentedSecondLabel', 4, 'Cinema', 'glyph'),
    ]),
    'menu': ('Menu.pxd', [
        ('segmentedTrack', 17, 'Rectángulo', 'shape'),
        ('segmentedSelection', 13, 'Rectángulo', 'shape'),
        ('segmentedFirstLabel', 5, 'Photo', 'glyph'),
        ('segmentedSecondLabel', 4, 'Cinema', 'glyph'),
        ('segmentedThirdLabel', 3, 'Press', 'glyph'),
        ('panel', 68, 'Rectángulo redondeado copia 5', 'shape'),
        ('grabber', 19, 'Rectángulo redondeado', 'shape'),
        ('optionCircles', (33, 30, 27, 48, 45, 42, 63, 60, 57), 'Botón', 'circles'),
    ]),
    'filters': ('Filters.pxd', [
        ('title', 8, '[Nombre del filtro]', 'glyph'),
        ('backButton', 13, 'Círculo copia 5', 'shape'),
        ('backGlyph', 11, '􀯶', 'glyph'),
        ('previousThumbnail', 4, 'Rectángulo copia', 'shape'),
        ('currentThumbnail', 5, 'Rectángulo', 'shape'),
        ('nextThumbnail', 3, 'Rectángulo copia 3', 'shape'),
        ('customizeButton', 16, 'Rectángulo copia', 'shape'),
        ('customizeLabel', 9, 'Personalizar', 'glyph'),
    ]),
    'recording': ('Record-recording.pxd', [
        ('pauseGlyph', 5, '􀊆', 'glyph'),
        ('stopSymbol', 6, 'Símbolo', 'shape'),
        ('stopRing', 8, 'Óvalo copia 5', 'shape'),
        ('stopFace', 10, 'Óvalo copia 6', 'shape'),
        ('recordFace', 18, 'Óvalo copia 6', 'shape'),
        ('timerLabel', 14, '00:00', 'glyph'),
        ('timerBackground', 15, 'Rectángulo', 'shape'),
    ]),
    'contextual': ('Contextual.pxd', [
        ('main1', 36, 'Rectángulo copia 3', 'shape'),
        ('main2', 25, 'Rectángulo copia 3', 'shape'),
        ('special1', 15, 'Rectángulo copia 3', 'shape'),
        ('special2', 5, 'Rectángulo copia 3', 'shape'),
        ('mainContent', 37, 'Rectángulo copia 3', 'shape'),
        ('specialContent', 16, 'Rectángulo copia 3', 'shape'),
        ('title', 35, 'Panel 1', 'text'),
    ]),
    'zoom': ('MainZoom.pxd', [
        ('wheel', 78, 'Círculo', 'shape'),
        # La lectura actual: el factor («2 ×») y debajo la focal («52MM»), más tenue; y la marca fija del centro
        ('currentFactorLabel', 46, '2 × 52MM ', 'glyph'),
        ('currentFocalLabel', 47, 'Figura', 'glyph'),
        ('centerTick', 52, 'Línea copia', 'stroke'),
    ]),
}


CONTINUOUS_CORNER_EXTENT = 1.52866


def _is_continuous(commands) -> bool:
    """Esquina continua (superelipse de iOS): tres curvas seguidas por esquina antes del primer tramo recto."""
    kinds = [c[0] for c in commands[:5]]
    return kinds == ['M', 'C', 'C', 'C', 'L']


class DesignV2Builder:
    def __init__(self, folder: Path):
        self.folder = Path(folder)

    def build(self) -> dict:
        out = {}
        for key, (filename, tokens) in DOCUMENTS.items():
            document = PxdDocument(self.folder / filename)
            reader = _DocumentReader(document, filename)
            out[key] = {'document': filename, 'tokens': {token: reader.read(layer, name, kind) for token, layer, name, kind in tokens}}
        return out


class _DocumentReader:
    def __init__(self, document: PxdDocument, filename: str):
        self.doc = document
        self.filename = filename
        self.canvas = document.canvas_points
        self.k = V1_CANVAS_WIDTH / self.canvas[0]

    def read(self, layer_id, name, kind):
        if kind == 'circles':
            return self.circles(layer_id, name)
        layer = self._layer(layer_id, name)
        return getattr(self, kind)(layer)

    def _layer(self, layer_id, name):
        layer = self.doc.layers.get(layer_id)
        if layer is None or layer.name != name:
            found = None if layer is None else layer.name
            raise SystemExit(f'La capa {layer_id} de {self.filename} ya no es «{name}»: {found}. Revisa freyja_design/v2.py.')
        return layer

    def _scaled(self, rect):
        return [round(v * self.k, 4) for v in rect]

    def _commands(self, layer):
        return path_commands(layer, self.canvas[1])

    def _fill(self, layer):
        styles = layer.props.get('styles-data')
        fills = [f[1] for f in (styles[1].get('f') or [])] if styles else []
        fills = [f for f in fills if f.get('E', 1)]
        if not fills or 'c' not in fills[0]:
            return [1, 1, 1, 1], 1.0
        return [round(v, 6) for v in fills[0]['c'][1]['c']], fills[0].get('o', 1.0)

    def _stroke(self, layer):
        styles = layer.props.get('styles-data')
        strokes = [s[1] for s in (styles[1].get('s') or [])] if styles else []
        strokes = [s for s in strokes if s.get('E', 1)]
        if not strokes:
            return None
        return {'rgba': [round(v, 6) for v in strokes[0]['c'][1]['c']],
                'width': round(strokes[0].get('W', 1) * self.k / TEXT_BACKING_SCALE, 4)}

    @staticmethod
    def _corner_radius(commands):
        curves = [c for c in commands if c[0] == 'C']
        if not curves:
            return 0.0
        start = commands[0]
        if _is_continuous(commands):
            # La esquina continua ocupa 1,52866 veces su radio nominal (la de iOS)
            return abs(start[2] - commands[3][-1]) / CONTINUOUS_CORNER_EXTENT
        return abs(curves[0][-2] - start[1])

    def shape(self, layer):
        commands = self._commands(layer)
        rgba, fill_opacity = self._fill(layer)
        frame = bounds(commands)
        radius = self._corner_radius(commands)
        # Un círculo o una cápsula: el radio es medio lado corto
        radius = min(radius, min(frame[2], frame[3]) / 2)
        return {'frame': self._scaled(frame), 'cornerRadius': round(radius * self.k, 4), 'continuous': _is_continuous(commands),
                'rgba': rgba,
                'opacity': round(layer.props['opct-nrm'] * fill_opacity, 6)}

    def glyph(self, layer):
        rgba, fill_opacity = self._fill(layer)
        return {'frame': self._scaled(bounds(self._commands(layer))), 'rgba': rgba,
                'opacity': round(layer.props['opct-nrm'] * fill_opacity, 6)}

    def stroke(self, layer):
        stroke = self._stroke(layer)
        if stroke is None:
            raise SystemExit(f'La capa {layer.id} de {self.filename} ya no tiene trazo.')
        return {'frame': self._scaled(bounds(self._commands(layer))), 'rgba': stroke['rgba'], 'opacity': round(layer.props['opct-nrm'], 6)}

    def ticks(self, group):
        ticks = sorted((self._scaled(bounds(self._commands(child))), self._stroke(child)) for child in group.children if child.kind == 'shape')
        if not ticks:
            raise SystemExit(f'El grupo {group.id} de {self.filename} ya no tiene marcas.')
        xs = [round(frame[0] + frame[2] / 2, 4) for frame, _ in ticks]
        first, stroke = ticks[0]
        return {'centersX': xs, 'top': first[1], 'height': first[3], 'stroke': stroke}

    def circles(self, group_ids, name):
        frames = []
        for group_id in group_ids:
            group = self._layer(group_id, name if group_id in (33, 48, 63) else self.doc.layers[group_id].name)
            circle = next(child for child in group.children if child.name == 'Círculo copia 5')
            frames.append(self.shape(circle)['frame'])
        return sorted(frames, key=lambda f: (round(f[1] / 10), f[0]))

    def _text_objects(self, layer):
        raw = layer.props['text-stringData']
        container = json.loads(raw.decode() if isinstance(raw, bytes) else raw)['versionSpecifiContainer']
        return plistlib.loads(base64.b64decode(container['stringNSCodingData']))['$objects']

    def runs(self, layer):
        objects = self._text_objects(layer)
        styles = [json.loads(o)[1] for o in objects if isinstance(o, bytes) and o.startswith(b'[1,{')]
        colors = [[float(v) for v in o['NSComponents'].split()] for o in objects if isinstance(o, dict) and 'NSComponents' in o]
        # Un tramo sin color propio hereda el del anterior
        grays = [round(colors[min(i, len(colors) - 1)][0], 6) for i in range(len(styles))]
        return {'runSizes': [round(st['s'] / TEXT_BACKING_SCALE * self.k, 4) for st in styles], 'runGrays': grays}

    def bloom(self, layer):
        effect = next((e for e in layer.props.get('effects', []) if e.get('type') == 'PTBloom' and e.get('enabled')), None)
        if effect is None:
            raise SystemExit(f'La capa {layer.id} de {self.filename} ya no tiene «Bloom». Revisa freyja_design/v2.py.')
        # El radio está en píxeles a 2×
        return {'bloomRadius': round(effect['params']['inputRadius'] / TEXT_BACKING_SCALE * self.k, 4),
                'intensity': round(effect['params']['inputIntensity'], 6)}

    def text(self, layer):
        p = layer.props
        w, h = p['size'][0] * p['scale'][0], p['size'][1] * p['scale'][1]
        inset_x, inset_y = p.get('text-insets', [0, 0])
        x = p['position'][0] - w / 2 + inset_x
        y = self.canvas[1] - p['position'][1] - h / 2 + inset_y
        raw = p['text-stringData']
        container = json.loads(raw.decode() if isinstance(raw, bytes) else raw)['versionSpecifiContainer']
        objects = plistlib.loads(base64.b64decode(container['stringNSCodingData']))['$objects']
        style = next(json.loads(o)[1] for o in objects if isinstance(o, bytes) and o.startswith(b'[1,{'))
        color = next(o for o in objects if isinstance(o, dict) and 'NSComponents' in o)
        _, _, face = style['n'].partition('-')
        if face not in WEIGHTS:
            raise SystemExit(f'La capa {layer.id} de {self.filename} usa {style["n"]}: falta su peso en v2.py.')
        weight = WEIGHTS[face]
        if style.get('b') == 1 and weight == 'regular':
            weight = 'bold'
        components = [float(v) for v in color['NSComponents'].split()]
        gray = components[0] if len(components) <= 2 else components[0]
        return {'frame': self._scaled([x, y, w - 2 * inset_x, h - 2 * inset_y]),
                'size': round(style['s'] / TEXT_BACKING_SCALE * self.k, 4), 'weight': weight,
                'gray': round(gray, 6), 'opacity': round(p['opct-nrm'], 6)}


# ---------- Swift ----------
SCREEN_DOCS = {
    'noCamera': 'Pantalla sin permiso de cámara (NoCamera.pxd).',
    'config': 'Panel de parámetro genérico (Configs.pxd).',
    'menu': 'Hoja de ajustes con el segmentado de perfiles (Menu.pxd).',
    'filters': 'Selector de filtros sobre la barra inferior (Filters.pxd).',
    'recording': 'Botón de grabar, detener, pausa y tiempo (Record-recording.pxd).',
    'contextual': 'Paneles contextuales: Main 1 y 2 oscuros, Special 1 y 2 de cristal claro (Contextual.pxd).',
    'zoom': 'Rueda del zoom (MainZoom.pxd).',
}


def _number(value) -> str:
    text = f'{value:.4f}'.rstrip('0').rstrip('.')
    return '0' if text in ('-0', '') else text


def _rect(frame) -> str:
    x, y, w, h = frame
    return f'CGRect(x: {_number(x)}, y: {_number(y)}, width: {_number(w)}, height: {_number(h)})'


def _rgba(rgba) -> str:
    r, g, b, a = rgba
    return f'RGBA(red: {_number(r)}, green: {_number(g)}, blue: {_number(b)}, alpha: {_number(a)})'


def _token_swift(value) -> str:
    if isinstance(value, list):
        return '[\n' + ',\n'.join(f'            {_rect(frame)}' for frame in value) + ',\n        ]'
    if 'runSizes' in value:
        sizes = ', '.join(_number(v) for v in value['runSizes'])
        grays = ', '.join(_number(v) for v in value['runGrays'])
        return f'DesignV2TextRuns(sizes: [{sizes}], grays: [{grays}])'
    if 'bloomRadius' in value:
        return f'DesignV2Bloom(radius: {_number(value["bloomRadius"])}, intensity: {_number(value["intensity"])})'
    if 'centersX' in value:
        xs = ', '.join(_number(x) for x in value['centersX'])
        stroke = value['stroke']
        return (f'DesignV2Ticks(centersX: [{xs}], top: {_number(value["top"])}, height: {_number(value["height"])}, '
                f'strokeColor: {_rgba(stroke["rgba"])}, strokeWidth: {_number(stroke["width"])})')
    if 'size' in value:
        return (f'DesignV2Text(frame: {_rect(value["frame"])}, size: {_number(value["size"])}, weight: .{value["weight"]}, '
                f'gray: {_number(value["gray"])}, opacity: {_number(value["opacity"])})')
    if 'cornerRadius' in value:
        return (f'DesignV2Shape(frame: {_rect(value["frame"])}, cornerRadius: {_number(value["cornerRadius"])}, '
                f'isContinuous: {"true" if value["continuous"] else "false"}, '
                f'color: {_rgba(value["rgba"])}, opacity: {_number(value["opacity"])})')
    return f'DesignV2Glyph(frame: {_rect(value["frame"])}, color: {_rgba(value["rgba"])}, opacity: {_number(value["opacity"])})'


def _type_name(value) -> str:
    if isinstance(value, list):
        return '[CGRect]'
    if 'runSizes' in value:
        return 'DesignV2TextRuns'
    if 'bloomRadius' in value:
        return 'DesignV2Bloom'
    if 'centersX' in value:
        return 'DesignV2Ticks'
    if 'size' in value:
        return 'DesignV2Text'
    return 'DesignV2Shape' if 'cornerRadius' in value else 'DesignV2Glyph'


def style_sheet_swift(spec: dict) -> str:
    lines = ['// GENERADO por Tools/design-import/generate.py desde Design/v2/*.pxd. No editar: regenerar.',
             '// Diseño v2 en puntos de diseño del lienzo de la pantalla principal (720 × 1560), origen arriba a la izquierda.',
             '// Las capas del v2 tienen nombres genéricos: el nombre de cada token lo pone freyja_design/v2.py.',
             'import CoreGraphics', '', 'nonisolated enum DesignV2StyleSheet {']
    for key, screen in spec.items():
        lines.append(f'    /// {SCREEN_DOCS[key]}')
        lines.append(f'    enum {key[0].upper() + key[1:]} {{')
        for token, value in screen['tokens'].items():
            lines.append(f'        static let {token}: {_type_name(value)} = {_token_swift(value)}')
        lines.append('    }')
        lines.append('')
    lines[-1] = '}'
    return '\n'.join(lines) + '\n'
