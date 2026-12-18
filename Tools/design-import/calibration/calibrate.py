#!/usr/bin/env python3
"""Calibración contra el render que Pixelmator guarda en el .pxd (QuickLook/Preview.heic).

    python3 Tools/design-import/calibration/calibrate.py metrics          # error por región + imagen comparativa
    python3 Tools/design-import/calibration/calibrate.py shadows|frosted|gradient|dome|glass|pill|shutter [--write]
    python3 Tools/design-import/calibration/calibrate.py leak [--write]   # reajusta el light leak medido
    python3 Tools/design-import/calibration/calibrate.py sheet [--write]  # hoja de ajustes (CámaraMenú.pxd): panel medido + informe

Cada barrido renderiza solo las etapas implicadas, mide el RMS en su región y, con --write, guarda el mejor valor
en freyja_design/data. Después hay que ejecutar generate.py.
"""
from __future__ import annotations

import argparse
import copy
import json
import math
import sys
from pathlib import Path

import numpy as np
from scipy import ndimage, optimize

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

from calibration import reference as ref  # noqa: E402
from freyja_design.pxd import PxdDocument  # noqa: E402
from freyja_design.recipe import DATA, RASTER_GALLERY, RASTER_PHOTO, SpecBuilder, load_calibration, load_light_leak  # noqa: E402
from freyja_design.settings_sheet import RASTER_SCREEN, SettingsSheetBuilder  # noqa: E402

REPO = HERE.parents[2]
K = 2.0  # píxeles por punto del render de Pixelmator
UI_TAGS = ['iconFilters', 'iconGrid', 'iconAspectRatio', 'iconFlash', 'iconLivePhoto', 'iconCameraModes', 'iconSwitchCamera', 'iconSettings',
           'glassPillBase', 'glassButtonLeftBase', 'glassButtonRightBase', 'glassButtonSwitchBase', 'galleryBase', 'shutterRim',
           'lensTickLeft', 'lensTickCenter', 'lensTickRight', 'lensLabelLeft', 'lensLabelCenter', 'lensLabelRight']


class Calibrator:
    def __init__(self, pxd: Path):
        self.doc = PxdDocument(pxd)
        self.preview = self.doc.preview_rgb()
        photo = self.doc.layer_bitmap_rgba(RASTER_PHOTO)
        self.photo = photo[..., :3]
        self.avatar = self.doc.layer_bitmap_rgba(RASTER_GALLERY)
        self.calibration = load_calibration()
        self.spec = SpecBuilder(self.doc, self.calibration).build()
        self.frame = self.spec['recipes']['referencePhotoFrame']
        self._background = None

    def spec_with(self, **overrides):
        calibration = copy.deepcopy(self.calibration) | overrides
        return SpecBuilder(self.doc, calibration).build()

    def background(self, spec=None):
        if spec is None:
            if self._background is None:
                self._background = (ref.Scene(self.spec, K), None)
                self._background = (self._background[0], ref.render_background(self._background[0], self.photo, self.frame))
            return self._background
        scene = ref.Scene(spec, K)
        return scene, ref.render_background(scene, self.photo, self.frame)

    # ---------- regiones ----------
    def region(self, tag, margin=0.0, scene=None):
        scene = scene or self.background()[0]
        x, y, w, h = scene.shapes[tag]['bounds']
        return (scene.x_pt >= x - margin) & (scene.x_pt <= x + w + margin) & (scene.y_pt >= y - margin) & (scene.y_pt <= y + h + margin)

    def ui_free(self, margin_pt=20.0):
        scene = self.background()[0]
        union = np.zeros((scene.height_px, scene.width_px), bool)
        for tag in UI_TAGS:
            union |= scene.coverage(tag) > 0
        return ~ndimage.binary_dilation(union, iterations=int(margin_pt * K))

    def rms(self, image, mask):
        difference = (image - self.preview)[mask]
        return float(np.sqrt((difference ** 2).mean()))

    def scan(self, key, values, stage, mask, write):
        results = []
        for value in values:
            spec = self.spec_with(**{key: value})
            results.append((self.rms(stage(spec), mask), value))
            print(f'  {key} = {value:<8} RMS {results[-1][0] * 255:.3f}/255', flush=True)
        best = min(results)
        print(f'Mejor {key} = {best[1]} (actual {self.calibration[key]})')
        if write:
            self.write_calibration({key: best[1]})

    def write_calibration(self, values):
        path = DATA / 'calibration.json'
        data = json.loads(path.read_text())
        data.update(values)
        path.write_text(json.dumps(data, indent=2) + '\n')
        print(f'Escrito en {path.relative_to(REPO)}; ejecuta generate.py')

    # ---------- comandos ----------
    def metrics(self):
        image = ref.render(self.spec, self.photo, self.frame, K, self.avatar)
        scene = self.background()[0]
        regions = {
            'Total': np.ones(image.shape[:2], bool),
            'Foto sin interfaz (suelo de compresión)': (scene.y_pt > 220) & (scene.y_pt < 970),
            'Barra superior e iconos': self.region('scrimTop'),
            'Cúpula y etiquetas': self.region('lensDialDomeLightMask'),
            'Barra inferior': self.region('scrimBottom'),
            'Obturador': self.region('shutterRim', 15),
            'Botón de modos': self.region('glassButtonLeftBase', 5),
            'Botón de ajustes': self.region('glassButtonRightBase', 5),
            'Botón cambiar cámara': self.region('glassButtonSwitchBase', 5),
            'Píldora de zoom': self.region('glassPillBase', 5),
            'Galería': self.region('galleryBase', 5),
        }
        report = [{'region': name, 'rms255': round(self.rms(image, mask) * 255, 2)} for name, mask in regions.items()]
        for row in report:
            print(f'{row["region"]:<42} {row["rms255"]:>6.2f}/255')
        (REPO / 'Design/calibration-report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
        from PIL import Image
        to8 = lambda a: (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
        strip = np.concatenate([to8(self.preview), to8(image), to8(0.5 + (image - self.preview) * 4)], 1)
        Image.fromarray(strip).resize((1080, 780), Image.LANCZOS).save(REPO / 'Design/calibration-comparison.png')
        print('Escrito Design/calibration-report.json y Design/calibration-comparison.png')

    def shadows(self, write):
        scene, background = self.background()
        self.scan('shadowSigmaPerBlur', [0.2, 0.225, 0.25, 0.275, 0.3],
                  lambda spec: ref.render_icons(ref.Scene(spec, K), background), self.region('scrimTop'), write)

    def frosted(self, write):
        self.scan('frostedSigma', [6.0, 7.0, 8.0, 9.0, 10.0], lambda spec: self.background(spec)[1],
                  (self.region('scrimTop') | self.region('scrimBottom')) & self.ui_free(), write)

    def gradient(self, write):
        self.scan('gradientSmoothness', [0.0, 0.25, 0.454, 0.6, 1.0], lambda spec: self.background(spec)[1],
                  (self.region('scrimTop') | self.region('scrimBottom')) & self.ui_free(), write)

    def dome(self, write):
        mask = self.region('lensDialDomeLightMask') & self.ui_free(6)
        self.scan('domeSigma', [5.0, 5.5, 6.0, 6.5, 7.0], lambda spec: self.background(spec)[1], mask, write=False)
        # Foco: ganancia por píxel = observado / (desenfoque · 2^EV), ajustada con un CISpotLight simétrico
        scene = ref.Scene(self.spec, K)
        # Foco neutro (luz cenital muy lejana, concentración 0): ganancia 1 en todo el plano
        neutral = {'light': [360.0, 0.0, 1e9], 'target': [360.0, 0.0, 0.0], 'concentration': 0.0, 'gain': 1.0}
        before = ref.render_background(ref.Scene(self.spec_with(spotlight=neutral), K), self.photo, self.frame)
        inner = ndimage.binary_erosion(scene.coverage('lensDialDomeLightMask') > 0.99, iterations=24) & self.ui_free(6)
        observed = (self.preview[inner] * before[inner]).sum(-1) / np.maximum((before[inner] ** 2).sum(-1), 1e-9)
        x, y = scene.x_pt[inner], scene.y_pt[inner]

        def residual(q):
            light_y, light_z, concentration, gain = q
            spot = {'light': [360.0, light_y, light_z], 'target': [360.0, -1500.0, 0.0], 'concentration': concentration, 'gain': gain}
            return ref.spotlight_gain(x, y, spot) - observed

        current = self.calibration['spotlight']
        fit = optimize.least_squares(residual, [current['light'][1], current['light'][2], current['concentration'], current['gain']],
                                     bounds=([1200, 1, 0.01, 0.01], [4000, 2500, 50, 100]))
        light_y, light_z, concentration, gain = (round(float(v), 4) for v in fit.x)
        candidate = {'light': [360.0, light_y, light_z], 'target': [360.0, -1500.0, 0.0], 'concentration': concentration, 'gain': gain}
        fitted = self.rms(self.background(self.spec_with(spotlight=candidate))[1], mask)
        print(f'Foco ajustado: luz (360, {light_y}, {light_z}), concentración {concentration}, ganancia {gain}')
        print(f'  RMS de la cúpula {fitted * 255:.3f}/255 (actual {self.rms(self.background()[1], mask) * 255:.3f}/255)')
        if write and fitted < self.rms(self.background()[1], mask):
            self.write_calibration({'spotlight': candidate})

    def glass(self, write):
        scene, background = self.background()
        names = ['buttonLeft', 'buttonRight', 'buttonSwitch']
        mask = self.region('glassButtonLeftBase', 8) | self.region('glassButtonRightBase', 8) | self.region('glassButtonSwitchBase', 8)
        def stage(spec):
            scene = ref.Scene(spec, K)
            return ref.render_icons(scene, ref.render_glass(scene, background, names=names))
        self.scan('bloomSigmaPerRadius', [0.4, 0.45, 0.5, 0.55, 0.6], stage, mask, write)

    def pill(self, write):
        """El factor de tilt-shift lo comparten la píldora, los botones y el obturador: se mide sobre los tres."""
        scene, background = self.background()
        mask = (self.region('glassPillBase', 10) | self.region('glassButtonLeftBase', 8) | self.region('glassButtonRightBase', 8)
                | self.region('glassButtonSwitchBase', 8) | self.region('shutterRim', 15))

        def stage(spec):
            scene = ref.Scene(spec, K)
            # Sin el light leak el anillo del obturador domina el error y el barrido no discrimina
            return ref.render_leak(scene, ref.render_icons(scene, ref.render_glass(scene, ref.render_shutter(scene, background))))
        self.scan('tiltShiftSigmaPerRadius', [0.42, 0.5, 0.6, 0.7, 0.8], stage, mask, write)

    def shutter(self, write):
        scene, background = self.background()
        center = np.array(self.spec['recipes']['shutter']['lightLeak']['center'])
        radius = np.hypot(scene.x_pt - center[0], scene.y_pt - center[1])
        outer = (radius > 67) & (radius < 115)
        stage = lambda spec: ref.render_shutter(ref.Scene(spec, K), background)
        self.scan('gaussianSigmaPerRadius', [0.75, 0.78, 0.8, 0.82, 0.85], stage, outer, write)
        self.scan('bokehDiscRadiusPerRadius', [0.4, 0.45, 0.5, 0.55, 0.6], stage, outer, write)

    def leak(self, write):
        """Tinte = observado / sin leak, por anillos de 0,5 pt, con un punto caliente angular común."""
        scene, background = self.background()
        without = ref.render_icons(scene, ref.render_glass(scene, ref.render_shutter(scene, background)))
        center = np.array(self.spec['recipes']['shutter']['lightLeak']['center'])
        dx, dy = scene.x_pt - center[0], scene.y_pt - center[1]
        radius, theta = np.hypot(dx, dy), np.arctan2(-dy, dx)
        ratio = np.clip(self.preview / np.maximum(without, 1e-3), 0, 1.5)
        start, step, count = 48.0, 0.5, 35
        best = None
        for angle in np.radians(np.arange(-90, -10, 5)):
            for kappa in (0.5, 1.0, 2.0, 3.0, 4.0):
                weight = np.exp(kappa * (np.cos(theta - angle) - 1))
                base, hotspot, predicted = np.ones((count, 3)), np.zeros((count, 3)), np.ones_like(ratio)
                for i in range(count):
                    ring = (radius >= start + i * step) & (radius < start + (i + 1) * step)
                    design = np.stack([np.ones(ring.sum()), weight[ring]], -1)
                    for c in range(3):
                        coefficients, *_ = np.linalg.lstsq(design, ratio[ring][:, c], rcond=None)
                        base[i, c], hotspot[i, c] = coefficients
                        predicted[ring, c] = design @ coefficients
                error = self.rms(without * predicted, radius < 75)
                if best is None or error < best[0]:
                    best = (error, angle, kappa, base, hotspot)
        error, angle, kappa, base, hotspot = best
        print(f'Light leak: RMS {error * 255:.2f}/255 (sin leak {self.rms(without, radius < 75) * 255:.2f}/255), ángulo {math.degrees(angle):.0f}°, kappa {kappa}')
        if write:
            current = load_light_leak()
            payload = {'_comment': json.loads((DATA / 'light_leak_rigel.json').read_text())['_comment'],
                       'radiusStart': start, 'radiusStep': step, 'hotspotAngle': float(angle), 'hotspotKappa': kappa,
                       'base': np.round(base, 5).tolist(), 'hotspot': np.round(hotspot, 5).tolist()}
            (DATA / 'light_leak_rigel.json').write_text(json.dumps(payload, indent=1) + '\n')
            print(f'Escrito freyja_design/data/light_leak_rigel.json (antes {len(current["base"])} anillos); ejecuta generate.py')


class SheetCalibrator:
    """La hoja de ajustes se mide sobre la foto aplanada de CámaraMenú.pxd (la pantalla de cámara ya compuesta),
    igual que en la app se compone sobre la salida del resto de la escena."""
    PANEL_COLUMNS, PANEL_ROWS = 3, 4

    def __init__(self, pxd: Path):
        self.doc = PxdDocument(pxd)
        self.app_canvas = SpecBuilder(PxdDocument(REPO / 'Design' / 'Cámara copia.pxd')).canvas
        self.preview = self.doc.preview_rgb()
        # Píxeles por punto de la app en la vista previa: Pixelmator la reduce a 4096 px de alto (1560 pt de la app)
        self.k = self.preview.shape[0] / self.app_canvas[1]
        from PIL import Image
        screen = self.doc.layer_bitmap_rgba(RASTER_SCREEN)[..., :3]
        size = (self.preview.shape[1], self.preview.shape[0])
        self.base = np.stack([np.asarray(Image.fromarray(screen[..., c].astype(np.float32), 'F').resize(size, Image.BOX))
                              for c in range(3)], -1).astype(np.float64)

    def spec(self, panel_model=None):
        sheet = SettingsSheetBuilder(self.doc, self.app_canvas, panel_model=panel_model).build()
        scene_spec = {'canvas': {'width': self.app_canvas[0], 'height': self.app_canvas[1]}, 'shapes': sheet['shapes'], 'recipes': {}}
        return sheet, ref.Scene(scene_spec, self.k)

    def ui_mask(self, scene, sheet, margin_pt):
        union = np.zeros((scene.height_px, scene.width_px), bool)
        for shape in sheet['shapes'][1:]:
            union |= scene.coverage(shape['tag']) > 0
        return ndimage.binary_dilation(union, iterations=int(margin_pt * self.k))

    def fit_panel(self, write):
        sheet, scene = self.spec(panel_model={'columns': 1, 'rows': 1, 'offset': [0], 'gain': [0]})
        bounds = scene.shapes['settingsSheet']['bounds']
        coverage = scene.coverage('settingsSheet')
        inside = (ndimage.binary_erosion(coverage > 0.999, iterations=4)) & ~self.ui_mask(scene, sheet, 14)
        x, y = scene.x_pt[inside], scene.y_pt[inside]
        target = self.preview[inside].mean(-1)
        lum = ref.luminance(self.base)[..., 0][inside]
        columns, rows = self.PANEL_COLUMNS, self.PANEL_ROWS
        identity = np.eye(columns * rows)
        basis = np.stack([ref.bilinear_field(x, y, identity[i], columns, rows, bounds) for i in range(columns * rows)], -1)
        design = np.concatenate([basis, basis * lum[:, None]], -1)
        solution, *_ = np.linalg.lstsq(design, target, rcond=None)
        model = {'columns': columns, 'rows': rows,
                 'offset': [round(float(v), 6) for v in solution[:columns * rows]],
                 'gain': [round(float(v), 6) for v in solution[columns * rows:]]}
        error = float(np.sqrt(np.mean((design @ solution - target) ** 2)))
        print(f'Panel: rejilla {columns} × {rows}, RMS {error * 255:.2f}/255 en {inside.sum()} píxeles sin controles')
        if write:
            payload = {'_comment': 'Equivalente medido de la pila del panel de CámaraMenú.pxd (luminosidad, overlay, exposición, foco, '
                                   'bloom, light leak «Nebula» desaturado y velos): gris = desplazamiento + ganancia · luminancia del fondo, '
                                   'con ambos campos bilineales sobre una rejilla que cubre el panel. Se ajusta con calibrate.py sheet --write.'} | model
            (DATA / 'settings_sheet_panel.json').write_text(json.dumps(payload, indent=1) + '\n')
            print('Escrito freyja_design/data/settings_sheet_panel.json; ejecuta generate.py')
        return model

    def metrics(self, panel_model=None):
        sheet, scene = self.spec(panel_model)
        image = ref.render_settings_sheet(scene, self.base, sheet['recipe'])

        def region(tag, margin=0.0):
            x, y, w, h = scene.shapes[tag]['bounds']
            return (scene.x_pt >= x - margin) & (scene.x_pt <= x + w + margin) & (scene.y_pt >= y - margin) & (scene.y_pt <= y + h + margin)

        rms = lambda mask: round(float(np.sqrt(((image - self.preview)[mask] ** 2).mean())) * 255, 2)
        options = np.zeros(image.shape[:2], bool)
        for index in range(9):
            options |= region(f'settingsOption{index}Circle', 4) | region(f'settingsOption{index}Label', 8)
        regions = {
            'Hoja completa': region('settingsSheet', 6),
            'Panel sin controles': (scene.coverage('settingsSheet') > 0.999) & ~self.ui_mask(scene, sheet, 14),
            'Asa': region('settingsGrabber', 8),
            'Opciones (círculo, glifo y texto)': options,
            'Fuera de la hoja (suelo: foto aplanada)': ~region('settingsSheet', 6),
        }
        report = [{'region': name, 'rms255': rms(mask)} for name, mask in regions.items()]
        for row in report:
            print(f'{row["region"]:<42} {row["rms255"]:>6.2f}/255')
        (REPO / 'Design/settings-sheet-report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
        from PIL import Image
        to8 = lambda a: (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
        top = int(scene.shapes['settingsSheet']['bounds'][1] * self.k) - 20
        crop = lambda a: a[top:]
        strip = np.concatenate([to8(crop(self.preview)), to8(crop(image)), to8(0.5 + (crop(image) - crop(self.preview)) * 4)], 1)
        Image.fromarray(strip).resize((1080, int(1080 * strip.shape[0] / strip.shape[1])), Image.LANCZOS).save(REPO / 'Design/settings-sheet-comparison.png')
        print('Escrito Design/settings-sheet-report.json y Design/settings-sheet-comparison.png')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('command', choices=['metrics', 'shadows', 'frosted', 'gradient', 'dome', 'glass', 'pill', 'shutter', 'leak', 'sheet'])
    parser.add_argument('--pxd', type=Path, default=REPO / 'Design' / 'Cámara copia.pxd')
    parser.add_argument('--write', action='store_true', help='guarda el mejor valor en freyja_design/data')
    args = parser.parse_args()
    if args.command == 'sheet':
        sheet = SheetCalibrator(REPO / 'Design' / 'CámaraMenú.pxd')
        sheet.metrics(sheet.fit_panel(args.write))
        return 0
    calibrator = Calibrator(args.pxd)
    if args.command == 'metrics':
        calibrator.metrics()
    else:
        getattr(calibrator, args.command)(args.write)
    return 0


if __name__ == '__main__':
    sys.exit(main())
