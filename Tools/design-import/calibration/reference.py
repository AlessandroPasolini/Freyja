"""Renderer de referencia en NumPy. Replica operación por operación el pipeline Swift (CameraCompositeRenderer):
mismo orden, mismas fórmulas, mismos tokens. Sirve para calibrar contra el render de Pixelmator y para
generar los valores de referencia de las pruebas Swift."""
from __future__ import annotations

import math

import numpy as np
import skia
from scipy import ndimage
from scipy.signal import fftconvolve

VARIABLE_BLUR_LEVELS = 8   # igual que LayerImageFactory.variableBlurLevelCount


class Scene:
    def __init__(self, spec: dict, pixels_per_point: float):
        self.spec = spec
        self.shapes = {s['tag']: s for s in spec['shapes']}
        self.recipes = spec['recipes']
        self.k = pixels_per_point
        width, height = spec['canvas']['width'], spec['canvas']['height']
        self.width_px, self.height_px = int(round(width * self.k)), int(round(height * self.k))
        yy, xx = np.mgrid[0:self.height_px, 0:self.width_px].astype(np.float64)
        self.x_pt, self.y_pt = (xx + 0.5) / self.k, (yy + 0.5) / self.k
        self._coverage = {}

    def coverage(self, tag: str) -> np.ndarray:
        if tag not in self._coverage:
            shape = self.shapes[tag]
            info = skia.ImageInfo.Make(self.width_px, self.height_px, skia.ColorType.kAlpha_8_ColorType, skia.AlphaType.kPremul_AlphaType)
            surface = skia.Surface(info)
            canvas = surface.getCanvas()
            canvas.clear(skia.ColorTRANSPARENT)
            path = skia.Path()
            for command in shape['path']:
                values = [v * self.k for v in command[1:]]
                if command[0] == 'M':
                    path.moveTo(*values)
                elif command[0] == 'L':
                    path.lineTo(*values)
                elif command[0] == 'C':
                    path.cubicTo(*values)
                else:
                    path.close()
            paint = skia.Paint(AntiAlias=True, Color=skia.ColorBLACK)
            if shape['kind'] == 'stroke':
                paint.setStyle(skia.Paint.kStroke_Style)
                paint.setStrokeWidth(shape['strokeWidth'] * self.k)
                paint.setStrokeCap(skia.Paint.kRound_Cap)
            canvas.drawPath(path, paint)
            pixels = surface.makeImageSnapshot().toarray().astype(np.float64)
            self._coverage[tag] = (pixels[..., 0] if pixels.ndim == 3 else pixels) / 255.0
        return self._coverage[tag]


# ---------- primitivas (espejo de CompositeKernels.metal) ----------
def gaussian(image, sigma_px):
    if sigma_px <= 0.05:
        return image
    if image.ndim == 2:
        return ndimage.gaussian_filter(image, sigma_px, mode='constant')
    return np.stack([ndimage.gaussian_filter(image[..., c], sigma_px, mode='constant') for c in range(image.shape[-1])], -1)


def smoothstep(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def tilt_shift_amount(x, y, token):
    cx, cy = token['center']
    if token['kind'] == 'radial':
        distance = np.hypot(x - cx, y - cy)
    else:
        angle = token['angle']
        distance = np.abs((x - cx) * -math.sin(angle) + (y - cy) * -math.cos(angle))
    size, transition = token['focusSize'], token['transition']
    return smoothstep((distance - size * (1 - transition)) / max(size * transition, 1e-9))


def variable_blur(scene, image, mask, max_sigma_pt):
    levels = [gaussian(image, max_sigma_pt * scene.k * i / VARIABLE_BLUR_LEVELS) for i in range(VARIABLE_BLUR_LEVELS + 1)]
    out = levels[0]
    for i in range(1, VARIABLE_BLUR_LEVELS + 1):
        weight = np.clip(mask * VARIABLE_BLUR_LEVELS - (i - 1), 0, 1)[..., None]
        out = out * (1 - weight) + levels[i] * weight
    return out


def disc_ring_kernel(radius_px, ring_amount, ring_size):
    extent = int(math.ceil(radius_px)) + 2
    y, x = np.mgrid[-extent:extent + 1, -extent:extent + 1].astype(np.float64)
    distance = np.hypot(x, y)
    disc = np.clip(radius_px + 0.5 - distance, 0, 1)
    kernel = disc + ring_amount * np.clip(distance - radius_px * (1 - ring_size) + 0.5, 0, 1) * disc
    return kernel / kernel.sum()


def apply_effects(scene, image, effects):
    for effect in effects:
        (kind, p), = effect.items()
        if kind == 'bloom':
            image = image + p['intensity'] * (np.maximum(image, gaussian(image, p['sigma'] * scene.k)) - image)
        elif kind == 'tiltShift':
            image = variable_blur(scene, image, tilt_shift_amount(scene.x_pt, scene.y_pt, p), p['maxSigma'])
        elif kind == 'exposure':
            image = image.copy()
            image[..., :3] *= 2.0 ** p['ev']
        elif kind == 'gaussianBlur':
            image = gaussian(image, p['sigma'] * scene.k)
        elif kind == 'bokehDisc':
            kernel = disc_ring_kernel(p['radius'] * scene.k, p['ringAmount'], p['ringSize'])
            image = np.stack([fftconvolve(image[..., c], kernel, mode='same') for c in range(4)], -1)
        else:
            raise NotImplementedError(kind)
    return image


def premultiplied(coverage, color):
    alpha = coverage * color[3]
    return np.stack([alpha * color[0], alpha * color[1], alpha * color[2], alpha], -1)


def luminance(c): return 0.3 * c[..., 0:1] + 0.59 * c[..., 1:2] + 0.11 * c[..., 2:3]


def clip_color(c):
    l = luminance(c); n = c.min(-1, keepdims=True); x = c.max(-1, keepdims=True)
    c = np.where(n < 0, l + (c - l) * l / np.maximum(l - n, 1e-9), c)
    return np.where(x > 1, l + (c - l) * (1 - l) / np.maximum(x - l, 1e-9), c)


def blend_function(backdrop, source, mode):
    if mode == 'normal': return source
    if mode == 'screen': return 1 - (1 - backdrop) * (1 - source)
    if mode == 'overlay': return np.where(backdrop <= 0.5, 2 * backdrop * source, 1 - 2 * (1 - backdrop) * (1 - source))
    if mode == 'luminosity': return clip_color(backdrop + (luminance(source) - luminance(backdrop)))
    raise ValueError(mode)


def blend_layer(base, layer, mode, opacity):
    """(1−a)·Cb + a·clamp(B(Cb, Cs)); Cs sin recortar."""
    alpha = np.clip(layer[..., 3:4], 0, 1) * opacity
    source = np.maximum(layer[..., :3] / np.maximum(layer[..., 3:4], 1e-5), 0)
    return base * (1 - alpha) + np.clip(blend_function(base, source, mode), 0, 1) * alpha


def source_over(base, layer):
    return layer[..., :3] + base * (1 - layer[..., 3:4])


# ---------- campos analíticos (espejo de DesignSystem) ----------
def spotlight_gain(x, y, spot):
    lx, ly, lz = spot['light']; ax, ay, az = spot['target']
    to_light = np.stack([lx - x, ly - y, np.full_like(np.asarray(x, dtype=np.float64), lz)], -1)
    to_light = to_light / np.linalg.norm(to_light, axis=-1, keepdims=True)
    direction = np.array([ax - lx, ay - ly, az - lz]); direction /= np.linalg.norm(direction)
    cosine = np.clip(-(to_light @ direction), 0, None)
    return spot['gain'] * cosine ** spot['concentration'] * to_light[..., 2]


def leak_tint(x, y, leak):
    cx, cy = leak['center']
    radius = np.hypot(x - cx, y - cy)
    theta = np.arctan2(-(y - cy), x - cx)
    weight = np.exp(leak['hotspotKappa'] * (np.cos(theta - leak['hotspotAngle']) - 1))
    base, hotspot = np.array(leak['base']), np.array(leak['hotspot'])
    index = np.floor((radius - leak['radiusStart']) / leak['radiusStep']).astype(int)
    inside = (index >= 0) & (index < len(base))
    safe = np.clip(index, 0, len(base) - 1)
    return np.where(inside[..., None], base[safe] + hotspot[safe] * weight[..., None], 1.0)


def scrim_alpha(y, scrim, bounds):
    t = (y - bounds[1]) / bounds[3]
    if scrim['opaqueEdge'] == 'top':
        t = 1 - t
    t = np.clip(t, 0, 1)
    return scrim['opacity'] * (t + scrim['smoothness'] * (smoothstep(t) - t))


def dial_rest_angle(kind, index, dial):
    rest = dial[kind]['restAngles']
    if index == 0: return rest['center']
    if index == 1: return rest['left']
    if index == -1: return rest['right']
    return index * dial['detentDegrees']


def dial_center(kind, angle_degrees, dial):
    angles = dial['edgeAngleStart'] + dial['edgeAngleStep'] * np.arange(len(dial['edgeRadius']))
    edge = float(np.interp(angle_degrees, angles, dial['edgeRadius']))
    k = dial[kind]
    growth = k['insetGrowthLeft'] if angle_degrees > 0 else k['insetGrowthRight']
    radius = edge - (k['baseInset'] + growth * math.sin(math.radians(angle_degrees)) ** 2)
    a = math.radians(angle_degrees)
    return dial['pivot'][0] - radius * math.sin(a), dial['pivot'][1] - radius * math.cos(a)


# ---------- composición completa (espejo de CameraCompositeRenderer.compose, selector visible y sin pulsar) ----------
def render_background(scene, background_full_rgb, background_frame_pt):
    """Pasos 1–3: cristal esmerilado, luz de la cúpula y velos."""
    r, k = scene.recipes, scene.k
    left, top = int(round(-background_frame_pt[0] * k)), int(round(-background_frame_pt[1] * k))
    crop = lambda image: image[top:top + scene.height_px, left:left + scene.width_px]
    frosted = r['frostedPanels']
    out = crop(background_full_rgb).copy()
    blurred_source = crop(gaussian(background_full_rgb, frosted['source']['sigma'] * k)) * 2 ** frosted['source']['exposureEV']
    for tag in frosted['opaqueBlackShapes']:
        out = out * (1 - scene.coverage(tag)[..., None])
    keep = np.ones(out.shape[:2] + (1,))
    for clip in frosted['clipShapes']:
        keep = keep * (1 - scene.coverage(clip['shape'])[..., None] * clip['alpha'])
    out = out * keep * keep + blurred_source * (1 - keep)

    dome = r['lensDialLight']
    gain = spotlight_gain(scene.x_pt, scene.y_pt, dome['spotlight'])[..., None]
    lit = np.clip(gaussian(out, dome['sigma'] * k) * 2 ** dome['exposureEV'] * gain, 0, 1)
    mask = scene.coverage(dome['mask'])[..., None]
    out = out * (1 - mask) + lit * mask

    for scrim in r['scrims']:
        alpha = scene.coverage(scrim['mask']) * scrim_alpha(scene.y_pt, scrim, scene.shapes[scrim['mask']]['bounds'])
        out = out * (1 - alpha[..., None])
    return out


def render_shutter(scene, out):
    """Paso 4 sin light leak."""
    shutter = scene.recipes['shutter']
    stack = np.zeros(out.shape[:2] + (4,))
    for layer in shutter['layers']:
        image = apply_effects(scene, premultiplied(scene.coverage(layer['shape']), layer['color']), layer['effects']) * layer['opacity']
        stack = image + stack * (1 - image[..., 3:4])
    out = source_over(out, stack)
    clip = scene.coverage(shutter['clippedEffects']['clipShape'])[..., None]
    processed = apply_effects(scene, np.concatenate([out, np.ones(out.shape[:2] + (1,))], -1), shutter['clippedEffects']['effects'])[..., :3]
    out = out * (1 - clip) + processed * clip
    veil = shutter['luminosityVeil']
    return blend_layer(out, premultiplied(scene.coverage(veil['shape']), veil['color']), veil['blend'], veil['opacity'])


def render_glass(scene, out, avatar_rgba=None, names=None):
    """Paso 5."""
    r = scene.recipes
    for group in r['glass']:
        if names is not None and group['name'] not in names:
            continue
        for layer in group['layers']:
            image = apply_effects(scene, premultiplied(scene.coverage(layer['shape']), layer['color']), layer['effects'])
            out = blend_layer(out, image, layer['blend'], layer['opacity'])
        if group['name'] == 'gallery' and avatar_rgba is not None:
            out = source_over(out, _place_avatar(scene, avatar_rgba, r['galleryThumbnail']))
    return out


def render_icons(scene, out):
    for layer in scene.recipes['icons']:
        out = _draw_with_shadows(scene, out, layer)
    return out


def render_leak(scene, out):
    leak = scene.recipes['shutter']['lightLeak']
    mask = scene.coverage(leak['mask'])[..., None]
    return out * (1 - mask) + out * leak_tint(scene.x_pt, scene.y_pt, leak) * mask


def render_labels(scene, out):
    for layer in scene.recipes['lensLabels']:
        out = _draw_with_shadows(scene, out, layer)
    return out


def render(spec, background_full_rgb, background_frame_pt, pixels_per_point=2.0, avatar_rgba=None, apply_leak=True):
    scene = Scene(spec, pixels_per_point)
    out = render_background(scene, background_full_rgb, background_frame_pt)
    out = render_shutter(scene, out)
    out = render_glass(scene, out, avatar_rgba)
    out = render_icons(scene, out)
    if apply_leak:
        out = render_leak(scene, out)
    out = render_labels(scene, out)
    return np.clip(out, 0, 1)


def _draw_with_shadows(scene, out, layer):
    coverage = scene.coverage(layer['shape'])
    for shadow in layer['shadows']:
        alpha = gaussian(coverage, shadow['sigma'] * scene.k) * shadow['opacity']
        out = source_over(out, np.stack([alpha * shadow['color'][0], alpha * shadow['color'][1], alpha * shadow['color'][2], alpha], -1))
    return source_over(out, apply_effects(scene, premultiplied(coverage, layer['color']), layer['effects']) * layer['opacity'])


def _place_avatar(scene, avatar_rgba, token):
    # El avatar del documento es cuadrado como el hueco: estirarlo equivale al relleno con recorte central que la app
    # aplica a cualquier foto de la fototeca (PreparedScene.galleryThumbnail(from:)).
    from PIL import Image
    x, y, w, h = token['frame']
    size = (int(round(w * scene.k)), int(round(h * scene.k)))
    premul = np.concatenate([avatar_rgba[..., :3] * avatar_rgba[..., 3:4], avatar_rgba[..., 3:4]], -1)
    if size != premul.shape[1::-1]:
        premul = np.stack([np.asarray(Image.fromarray(premul[..., c].astype(np.float32), 'F').resize(size, Image.BILINEAR)) for c in range(4)], -1)
    layer = np.zeros((scene.height_px, scene.width_px, 4))
    x0, y0 = int(round(x * scene.k)), int(round(y * scene.k))
    layer[y0:y0 + size[1], x0:x0 + size[0]] = premul
    mask = 1 - token['maskDensity'] * (1 - scene.coverage(token['mask']))
    return layer * mask[..., None]


# ---------- hoja de ajustes (espejo de CameraCompositeRenderer.composeSettingsSheet, abierta y con todo encendido) ----------
def bilinear_field(x, y, values, columns, rows, bounds):
    """Campo bilineal sobre una rejilla de columns × rows puntos que cubre `bounds`; fuera se prolonga el borde."""
    grid = np.asarray(values, dtype=np.float64).reshape(rows, columns)
    u = np.clip((x - bounds[0]) / bounds[2], 0, 1) * (columns - 1)
    v = np.clip((y - bounds[1]) / bounds[3], 0, 1) * (rows - 1)
    i0, j0 = np.minimum(np.floor(u).astype(int), columns - 2), np.minimum(np.floor(v).astype(int), rows - 2)
    fu, fv = u - i0, v - j0
    return (grid[j0, i0] * (1 - fu) * (1 - fv) + grid[j0, i0 + 1] * fu * (1 - fv)
            + grid[j0 + 1, i0] * (1 - fu) * fv + grid[j0 + 1, i0 + 1] * fu * fv)


def settings_panel_gray(x, y, base_rgb, panel, bounds):
    """Equivalente medido de la pila del panel: gris = desplazamiento + ganancia · luminancia del fondo."""
    offset = bilinear_field(x, y, panel['offset'], panel['columns'], panel['rows'], bounds)
    gain = bilinear_field(x, y, panel['gain'], panel['columns'], panel['rows'], bounds)
    return np.clip(offset + gain * luminance(base_rgb)[..., 0], 0, 1)


def render_settings_sheet(scene, out, sheet):
    panel = sheet['panel']
    coverage = scene.coverage(panel['shape'])[..., None]
    gray = settings_panel_gray(scene.x_pt, scene.y_pt, out, panel, scene.shapes[panel['shape']]['bounds'])[..., None]
    out = out * (1 - coverage) + gray * coverage
    grabber = sheet['grabber']
    out = blend_layer(out, apply_effects(scene, premultiplied(scene.coverage(grabber['shape']), grabber['color']), grabber['effects']),
                      grabber['blend'], grabber['opacity'])
    for option in sheet['options']:
        circle = option['circle']
        out = blend_layer(out, apply_effects(scene, premultiplied(scene.coverage(circle['shape']), circle['color']), circle['effects']),
                          circle['blend'], circle['opacity'])
        out = _draw_with_shadows(scene, out, option['glyph'])
        out = _draw_with_shadows(scene, out, option['label'])
    return np.clip(out, 0, 1)
