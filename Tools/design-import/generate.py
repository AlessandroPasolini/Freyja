#!/usr/bin/env python3
"""Genera la hoja de estilos de Freyja desde el .pxd.

    python3 Tools/design-import/generate.py            # escribe los archivos generados
    python3 Tools/design-import/generate.py --check    # falla si alguno no coincide con lo que se generaría
"""
from __future__ import annotations

import argparse
import difflib
import io
import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(HERE))

from calibration import reference  # noqa: E402
from freyja_design import emit  # noqa: E402
from freyja_design.capture_settings import CaptureSettingsBuilder  # noqa: E402
from freyja_design.pxd import PxdDocument  # noqa: E402
from freyja_design.recipe import RASTER_GALLERY, RASTER_PHOTO, SpecBuilder  # noqa: E402
from freyja_design.settings_sheet import RASTER_SCREEN, SettingsSheetBuilder  # noqa: E402
from freyja_design import v2  # noqa: E402

DEFAULT_PXD = REPO / 'Design' / 'Cámara copia.pxd'
DEFAULT_MENU_PXD = REPO / 'Design' / 'CámaraMenú.pxd'
DEFAULT_CAPTURE_SETTINGS_PXD = REPO / 'Design' / 'Ajustes.pxd'
# Diseño v2: la carpeta «Freyja Pantallas» del autor, copiada tal cual
DEFAULT_V2_FOLDER = REPO / 'Design' / 'v2'
TEXT_OUTPUTS = {
    'style_sheet': REPO / 'Freyja/DesignSystem/Generated/CameraStyleSheet.swift',
    'shape_paths': REPO / 'Freyja/DesignSystem/Generated/CameraShapePaths.swift',
    'settings_sheet': REPO / 'Freyja/DesignSystem/Generated/SettingsSheetStyleSheet.swift',
    'capture_settings': REPO / 'Freyja/DesignSystem/Generated/CaptureSettingsStyleSheet.swift',
    'design_v2': REPO / 'Freyja/DesignSystem/Generated/DesignV2StyleSheet.swift',
    'json': REPO / 'Design/camera-style-sheet.json',
    'reference_values': REPO / 'FreyjaTests/Generated/ReferenceValues.swift',
}
FIXTURE = REPO / 'FreyjaTests/Fixtures/PixelmatorReference.heic'
# La app no lleva la foto ni el avatar del documento: muestra la cámara y la última foto de la fototeca.
# Solo las pruebas de fidelidad los usan, para recomponer la pantalla tal como la dibuja Pixelmator.
PHOTO_FIXTURE = REPO / 'FreyjaTests/Fixtures/ReferencePhoto.jpg'
GALLERY_FIXTURE = REPO / 'FreyjaTests/Fixtures/GalleryThumbnail.png'
SHEET_FIXTURE = REPO / 'FreyjaTests/Fixtures/SettingsSheetReference.heic'
SHEET_BACKGROUND_FIXTURE = REPO / 'FreyjaTests/Fixtures/SettingsSheetBackground.jpg'
SAMPLE_POINTS = [(360, 1000), (100, 1150), (600, 1100), (360, 1360), (402, 1342), (300, 1462.5), (360, 1300), (330, 1250), (180, 1480), (520, 1462.5),
                 (40, 700), (200, 900), (650, 1500)]
DIAL_ROTATIONS = [0.0, 12.5, -30.0, 47.0]


def reference_samples(spec: dict) -> dict:
    r = spec['recipes']
    shapes = {s['tag']: s for s in spec['shapes']}
    pill_radial = next(e['tiltShift'] for e in r['glass'][0]['layers'][0]['effects'] if 'tiltShift' in e)
    button_linear = next(e['tiltShift'] for e in r['glass'][1]['layers'][0]['effects'] if 'tiltShift' in e)
    panel = r['settingsSheet']['panel']
    panel_bounds = shapes[panel['shape']]['bounds']
    points = []
    for x, y in SAMPLE_POINTS:
        points.append({
            'point': [x, y],
            'spotlightGain': float(reference.spotlight_gain(x, y, r['lensDialLight']['spotlight'])),
            'leakTint': [float(v) for v in reference.leak_tint(float(x), float(y), r['shutter']['lightLeak'])],
            'scrimBottomAlpha': float(reference.scrim_alpha(y, r['scrims'][0], shapes['scrimBottom']['bounds'])),
            'scrimTopAlpha': float(reference.scrim_alpha(y, r['scrims'][1], shapes['scrimTop']['bounds'])),
            'pillRadialTiltShift': float(reference.tilt_shift_amount(x, y, pill_radial)),
            'buttonLinearTiltShift': float(reference.tilt_shift_amount(x, y, button_linear)),
            'settingsPanelOffset': float(reference.bilinear_field(x, y, panel['offset'], panel['columns'], panel['rows'], panel_bounds)),
            'settingsPanelGain': float(reference.bilinear_field(x, y, panel['gain'], panel['columns'], panel['rows'], panel_bounds)),
        })
    dial = []
    track = r['lensDial']
    for rotation in DIAL_ROTATIONS:
        for index in range(-2, 3):
            dial.append({'rotation': rotation, 'index': index,
                         'tick': reference.dial_center('tick', reference.dial_rest_angle('tick', index, track) + rotation, track),
                         'label': reference.dial_center('label', reference.dial_rest_angle('label', index, track) + rotation, track)})
    return {'points': points, 'dial': dial}


def sheet_fixtures(menu: PxdDocument) -> dict[Path, bytes]:
    """Vista previa del menú y su foto aplanada a la misma resolución, en sRGB: la prueba de fidelidad compone la hoja sobre ella."""
    import pillow_heif
    from PIL import Image
    pillow_heif.register_heif_opener()
    preview = Image.open(io.BytesIO(menu.preview_heic_bytes()))
    screen = menu.layer_bitmap_rgba(RASTER_SCREEN)[..., :3]
    resized = np.stack([np.asarray(Image.fromarray(screen[..., c].astype(np.float32), 'F').resize(preview.size, Image.BOX))
                        for c in range(3)], -1)
    jpeg = io.BytesIO()
    Image.fromarray((resized.clip(0, 1) * 255 + 0.5).astype('uint8'), 'RGB').save(jpeg, format='JPEG', quality=95, subsampling=0)
    return {SHEET_FIXTURE: menu.preview_heic_bytes(), SHEET_BACKGROUND_FIXTURE: jpeg.getvalue()}


def binary_outputs(document: PxdDocument) -> dict[Path, bytes]:
    from PIL import Image
    to_bytes = lambda array: (array.clip(0, 1) * 255 + 0.5).astype('uint8')
    photo = document.layer_bitmap_rgba(RASTER_PHOTO)
    jpeg = io.BytesIO()
    Image.fromarray(to_bytes(photo[..., :3]), 'RGB').save(jpeg, format='JPEG', quality=94, subsampling=0)
    avatar = document.layer_bitmap_rgba(RASTER_GALLERY)
    png = io.BytesIO()
    Image.fromarray(to_bytes(avatar), 'RGBA').save(png, format='PNG')
    return {FIXTURE: document.preview_heic_bytes(), PHOTO_FIXTURE: jpeg.getvalue(), GALLERY_FIXTURE: png.getvalue()}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--pxd', type=Path, default=DEFAULT_PXD)
    parser.add_argument('--menu-pxd', type=Path, default=DEFAULT_MENU_PXD)
    parser.add_argument('--capture-settings-pxd', type=Path, default=DEFAULT_CAPTURE_SETTINGS_PXD)
    parser.add_argument('--v2-folder', type=Path, default=DEFAULT_V2_FOLDER)
    parser.add_argument('--check', action='store_true', help='no escribe; falla si un archivo generado está desactualizado')
    args = parser.parse_args()
    for path, flag in ((args.pxd, '--pxd'), (args.menu_pxd, '--menu-pxd'), (args.capture_settings_pxd, '--capture-settings-pxd')):
        if not path.exists():
            print(f'No encuentro {path}. Copia el documento a Design/ o pasa {flag}.', file=sys.stderr)
            return 2
    missing_v2 = [name for name, _ in v2.DOCUMENTS.values() if not (args.v2_folder / name).exists()]
    if missing_v2:
        print(f'Faltan en {args.v2_folder}: {", ".join(missing_v2)}. Copia la carpeta «Freyja Pantallas» o pasa --v2-folder.', file=sys.stderr)
        return 2

    document = PxdDocument(args.pxd)
    spec = SpecBuilder(document).build()
    menu = PxdDocument(args.menu_pxd)
    sheet = SettingsSheetBuilder(menu, document.canvas_points).build()
    spec['shapes'] += sheet['shapes']
    spec['recipes']['settingsSheet'] = sheet['recipe']
    capture_settings = CaptureSettingsBuilder(PxdDocument(args.capture_settings_pxd)).build()
    texts = {
        TEXT_OUTPUTS['style_sheet']: emit.style_sheet_swift(spec),
        TEXT_OUTPUTS['shape_paths']: emit.shape_paths_swift(spec),
        TEXT_OUTPUTS['settings_sheet']: emit.settings_sheet_swift(spec),
        TEXT_OUTPUTS['capture_settings']: emit.capture_settings_swift(capture_settings),
        TEXT_OUTPUTS['design_v2']: v2.style_sheet_swift(v2.DesignV2Builder(args.v2_folder).build()),
        TEXT_OUTPUTS['json']: emit.style_sheet_json(spec, capture_settings),
        TEXT_OUTPUTS['reference_values']: emit.reference_values_swift(reference_samples(spec)),
    }

    if args.check:
        stale = []
        for path, text in texts.items():
            current = path.read_text() if path.exists() else ''
            if current != text:
                stale.append(path)
                diff = difflib.unified_diff(current.splitlines(), text.splitlines(), str(path), 'generado', lineterm='', n=1)
                print('\n'.join(list(diff)[:40]))
        missing = [path for path in binary_outputs(document) | sheet_fixtures(menu) if not path.exists()]
        for path in stale + missing:
            print(f'Desactualizado: {path.relative_to(REPO)}', file=sys.stderr)
        if stale or missing:
            print('Ejecuta python3 Tools/design-import/generate.py', file=sys.stderr)
            return 1
        print('Los archivos generados coinciden con el .pxd.')
        return 0

    for path, text in texts.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
    for path, data in (binary_outputs(document) | sheet_fixtures(menu)).items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    print(f'Generado desde {args.pxd.name}, {args.menu_pxd.name} y {args.capture_settings_pxd.name}: '
          f'{len(texts)} archivos de texto y los recursos.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
