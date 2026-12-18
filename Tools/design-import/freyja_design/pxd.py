"""Lectura del formato .pxd de Pixelmator Pro 5.

Un .pxd es un zip con `metadata.info` (SQLite), `data/<uuid>` (mapas de bits LZ4 de Apple) y `QuickLook/*.heic`.
Los valores escalares van serializados como '4-tP' + etiqueta de 4 caracteres invertida + longitud LE + carga útil.
"""
from __future__ import annotations

import base64
import io
import json
import plistlib
import re
import sqlite3
import struct
import tempfile
import zipfile
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

LAYER_KINDS = {1: 'raster', 3: 'shape', 4: 'group', 6: 'effects'}
JSON_KEYS = ('styles-data', 'effects-data', 'shape-shapeData', 'color-adjustments', 'content-rep-data')
ICC_PATTERN = re.compile(r'"icc":"[^"]*"')


@dataclass
class Layer:
    id: int
    identifier: str
    parent_identifier: str | None
    index_at_parent: int
    kind: str
    props: dict = field(default_factory=dict)
    children: list['Layer'] = field(default_factory=list)

    @property
    def name(self) -> str:
        return self.props.get('name', '')


def decode_value(raw):
    if not isinstance(raw, bytes) or not raw.startswith(b'4-tP'):
        return raw
    tag = raw[4:8][::-1].decode('latin1')
    length = struct.unpack('<I', raw[8:12])[0]
    payload = raw[12:12 + length]
    # Los flotantes van en big-endian; longitudes y enteros en little-endian
    if tag in ('PTFl', 'LDOp', 'Dble'):
        return struct.unpack('>d', payload)[0]
    if tag in ('PTPt', 'PTSz'):
        return list(struct.unpack('>dd', payload))
    if tag == 'Trns':
        return list(struct.unpack('>6d', payload))
    if tag == 'Strn':
        size = struct.unpack('<I', payload[:4])[0]
        return payload[4:4 + size].decode('utf-8')
    if tag == 'Blnd':
        return payload[::-1].decode('latin1').strip()
    if tag == 'LOpc':
        return struct.unpack('<H', payload)[0]
    if tag == 'UI64':
        return struct.unpack('<Q', payload)[0]
    if tag == 'SI16':
        return struct.unpack('<i', payload[:4])[0]
    return {'tag': tag, 'hex': payload.hex()}


def decode_cgpath(b64: str) -> list[list]:
    """CGPath serializado: cabecera UTF-16 de versión y después comandos ASCII con doubles big-endian.
    'E' cierra subtrazado y 'Z' termina el flujo."""
    data = base64.b64decode(b64)
    index = data.find(b'M')
    operands = {'M': 2, 'L': 2, 'Q': 4, 'C': 6, 'E': 0}
    commands = []
    while 0 <= index < len(data):
        command = chr(data[index]); index += 1
        if command == 'Z':
            break
        if command not in operands:
            raise ValueError(f'Comando CGPath desconocido {command!r} en {index}')
        count = operands[command]
        values = list(struct.unpack(f'>{count}d', data[index:index + 8 * count]))
        index += 8 * count
        commands.append([command] + values)
    return commands


def unarchive_ci_filter(b64: str):
    archive = plistlib.loads(base64.b64decode(b64))
    objects = archive['$objects']

    def resolve(value):
        if isinstance(value, plistlib.UID):
            return resolve_object(objects[value.data])
        return value

    def resolve_object(obj):
        if not isinstance(obj, dict):
            return obj
        class_name = objects[obj['$class'].data]['$classname'] if '$class' in obj else None
        if class_name == 'CIVector':
            return [obj.get(f'CI_{i}') for i in range(obj.get('CICount', 0))]
        if class_name in ('NSDictionary', 'NSMutableDictionary'):
            return {resolve(k): resolve(v) for k, v in zip(obj['NS.keys'], obj['NS.objects'])}
        if class_name in ('NSArray', 'NSMutableArray'):
            return [resolve(v) for v in obj['NS.objects']]
        out = {k: resolve(v) for k, v in obj.items() if k != '$class'}
        if class_name:
            out['__class'] = class_name
        return out

    return resolve(archive['$top']['root'])


def extract_effects(effects_json) -> list[dict]:
    found = []

    def walk(node):
        if isinstance(node, dict):
            if 'type' in node and 'effectUnkeyedContainer' in node:
                for unit in node['effectUnkeyedContainer']:
                    container = unit['versionSpecifiContainer']
                    entry = {
                        'type': node['type'],
                        'enabled': container.get('controlSetCommons', {}).get('versionSpecifiContainer', {}).get('isEnabled', True),
                        'custom': container.get('customParameters', {}).get('versionSpecifiContainer', {}),
                        'params': {},
                    }
                    if 'CIFilterNSCodingData' in container:
                        params = unarchive_ci_filter(container['CIFilterNSCodingData'])
                        entry['params'] = {k.removeprefix('CI_'): v for k, v in params.items() if k != '__class'}
                    found.append(entry)
                return
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(effects_json)
    return found


def extract_subpaths(shape_json) -> list[dict]:
    """Cada subtrazado: comandos en px locales + colocación (t: traslación, S: tamaño px, p: centro en px de la capa, s: escala)."""
    found = []

    def walk(node):
        if isinstance(node, dict):
            if 'backingStorage' in node and 'geometry' in node:
                storage = node['backingStorage']['versionSpecifiContainer']
                placement = node['geometry'][1]
                backing = storage['geometry'][1]
                found.append({
                    'name': node.get('customName'),
                    'commands': decode_cgpath(storage['bezierPath']['versionSpecifiContainer']['dataFromCGPath']),
                    'translate': backing.get('t', [1, 0, 0, 1, 0, 0])[4:6],
                    'size_px': backing['S'],
                    'center_px': placement['p'],
                    'scale': placement.get('s', [1, 1]),
                    'visible': bool(node.get('isVisible', 1)),
                })
                return
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(shape_json)
    return found


def _decode_apple_lz4(data: bytes, offset: int) -> bytes:
    import lz4.block
    chunks, history = [], b''
    while True:
        magic = data[offset:offset + 4]
        if magic == b'bv4$':
            return b''.join(chunks)
        if magic == b'bv41':
            raw_size, compressed_size = struct.unpack('<II', data[offset + 4:offset + 12])
            # Los bloques están encadenados: el anterior hace de diccionario (ventana de 64 KiB)
            decoded = lz4.block.decompress(data[offset + 12:offset + 12 + compressed_size], uncompressed_size=raw_size, dict=history)
            offset += 12 + compressed_size
        elif magic == b'bv4-':
            raw_size = struct.unpack('<I', data[offset + 4:offset + 8])[0]
            decoded = data[offset + 8:offset + 8 + raw_size]
            offset += 8 + raw_size
        else:
            raise ValueError(f'Bloque LZ4 desconocido {magic!r}')
        chunks.append(decoded)
        history = (history + decoded)[-65536:]


class PxdDocument:
    def __init__(self, path: Path):
        self.path = Path(path)
        self._zip = zipfile.ZipFile(self.path)
        with tempfile.NamedTemporaryFile(suffix='.sqlite', delete=False) as handle:
            handle.write(self._zip.read('metadata.info'))
            self._sqlite_path = handle.name
        self._db = sqlite3.connect(f'file:{self._sqlite_path}?mode=ro', uri=True)
        self.layers: dict[int, Layer] = {}
        self.roots: list[Layer] = []
        self._load_layers()

    def _load_layers(self):
        by_identifier = {}
        for layer_id, identifier, parent, index, kind in self._db.execute(
                'select id, identifier, parent_identifier, index_at_parent, type from document_layers'):
            layer = Layer(layer_id, identifier, parent, index, LAYER_KINDS.get(kind, str(kind)))
            self.layers[layer_id] = layer
            by_identifier[identifier] = layer
        for layer_id, key, value in self._db.execute('select layer_id, key, value from layer_info'):
            layer = self.layers[layer_id]
            if key in JSON_KEYS:
                text = value.decode('utf-8') if isinstance(value, bytes) else value
                parsed = json.loads(ICC_PATTERN.sub('"icc":""', text))
                if key == 'shape-shapeData':
                    layer.props['subpaths'] = extract_subpaths(parsed)
                    layer.props['shapeSize_px'] = parsed['versionSpecifiContainer']['geometry'][1]['S']
                elif key == 'effects-data':
                    layer.props['effects'] = extract_effects(parsed)
                else:
                    layer.props[key] = parsed
            elif key != 'user-info-data':
                layer.props[key] = decode_value(value)
        for layer in self.layers.values():
            parent = by_identifier.get(layer.parent_identifier)
            (parent.children if parent else self.roots).append(layer)
        for layer in self.layers.values():
            layer.children.sort(key=lambda child: child.index_at_parent)
        self.roots.sort(key=lambda child: child.index_at_parent)

    @property
    def canvas_points(self) -> tuple[float, float]:
        raw = self._db.execute("select value from document_info where key='size'").fetchone()[0]
        width_px, height_px = struct.unpack('<QQ', raw[12:28])
        scale = next(iter(self.layers.values())).props.get('backingScale', 2.0)
        return width_px / scale, height_px / scale

    def layer_bitmap_rgba(self, layer_id: int) -> np.ndarray:
        """Mapa de bits de una capa ráster como float64 RGBA sin premultiplicar en sRGB."""
        row = self._db.execute('select identifier from layer_tiles where layer_id = ?', (layer_id,)).fetchone()
        if row is None:
            # Capas importadas sin editar: Pixelmator guarda el archivo original (PNG, HEIC…) en vez de teselas LZ4
            return self._original_content_rgba(self.layers[layer_id].identifier)
        identifier = row[0]
        uuid = decode_value(identifier)
        data = self._zip.read(f'data/{uuid}')
        width, height, bytes_per_row, _components, format_length = struct.unpack('<IIIII', data[28:48])
        raw = _decode_apple_lz4(data, 56 + format_length)
        rows = np.frombuffer(raw[:bytes_per_row * height], dtype=np.uint8).reshape(height, bytes_per_row)
        premultiplied = rows.view('<u2').reshape(height, width, 4).astype(np.float64) / 65535.0
        alpha = premultiplied[..., 3:4]
        rgb = np.where(alpha > 0, premultiplied[..., :3] / np.maximum(alpha, 1e-12), 0)
        return np.concatenate([rgb, alpha], -1)

    def preview_rgb(self) -> np.ndarray:
        """Render de Pixelmator guardado en el archivo (QuickLook/Preview.heic), sRGB float64."""
        import pillow_heif
        from PIL import Image
        pillow_heif.register_heif_opener()
        image = _to_srgb(Image.open(io.BytesIO(self._zip.read('QuickLook/Preview.heic'))), 'RGB')
        return np.asarray(image).astype(np.float64) / 255.0

    def _original_content_rgba(self, identifier: str) -> np.ndarray:
        import pillow_heif
        from PIL import Image
        pillow_heif.register_heif_opener()
        image = _to_srgb(Image.open(io.BytesIO(self._zip.read(f'data/{identifier}-OriginalContentSource'))), 'RGBA')
        return np.asarray(image).astype(np.float64) / 255.0

    def preview_heic_bytes(self) -> bytes:
        return self._zip.read('QuickLook/Preview.heic')


def _to_srgb(image, mode: str):
    """Convierte a sRGB si la imagen trae un perfil distinto (CámaraMenú.pxd guarda la vista previa y la foto en Display P3).
    Sin perfil se asume sRGB, como en el documento original."""
    from PIL import ImageCms
    icc = image.info.get('icc_profile')
    image = image.convert(mode)
    if not icc:
        return image
    source = ImageCms.ImageCmsProfile(io.BytesIO(icc))
    if 'sRGB' in (ImageCms.getProfileDescription(source) or ''):
        return image
    return ImageCms.profileToProfile(image, source, ImageCms.createProfile('sRGB'), outputMode=mode)
