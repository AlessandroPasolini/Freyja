"""Convierte las exportaciones del icono (con la máscara redondeada y el brillo de borde horneados) en iconos de iOS
a sangre completa: cuadrados, opacos y sin borde. iOS aplica su propia máscara y su propio borde.

    Tools/.venv/bin/python Tools/app-icon/full_bleed_icon.py \
        Design/AppIcon/Icon-iOS-Default-1024.png Freyja/Assets.xcassets/AppIcon.appiconset/AppIcon-Default-1024.png \
        Design/AppIcon/Icon-iOS-Dark-1024.png Freyja/Assets.xcassets/AppIcon.appiconset/AppIcon-Dark-1024.png

Supone, como en estas exportaciones, un fondo que solo varía en vertical fuera del motivo central.
"""
import sys
import numpy as np, cv2
from PIL import Image, ImageCms

RIM_FADE_START, RIM_FADE_END = 24.0, 34.0  # el brillo de borde horneado desaparece hacia los 22 px


def full_bleed(path):
    source = Image.open(path)
    rgba = np.asarray(source.convert('RGBA')).astype(np.float64)
    size = rgba.shape[0]
    solid = (rgba[..., 3] == 255).astype(np.uint8)
    # Margen a cero: el exterior de la imagen también es «fuera de la forma», o el brillo de los lados rectos sobrevive
    padded = cv2.copyMakeBorder(solid, 1, 1, 1, 1, cv2.BORDER_CONSTANT, value=0)
    dist = cv2.distanceTransform(padded, cv2.DIST_L2, 5)[1:-1, 1:-1]

    # Fondo: degradado que solo depende de y, medido a los lados de la lente y lejos del borde
    sample_columns = np.r_[40:180, size - 180:size - 40]
    inner = dist > 40
    background = np.full((size, 3), np.nan)
    for y in range(size):
        valid = inner[y, sample_columns]
        if valid.sum() > 20:
            background[y] = np.median(rgba[y, sample_columns, :3][valid], 0)
    rows = np.where(~np.isnan(background[:, 0]))[0]
    background[:rows[0]] = background[rows[0]]
    background[rows[-1] + 1:] = background[rows[-1]]

    # Grano del original, para que el relleno no muestre bandas junto al fondo tramado
    yy, xx = np.mgrid[0:size, 0:size]
    radius = np.hypot(xx - size / 2, yy - size / 2)
    clean = inner & (radius > 360) & (radius < 470)
    grain = float((rgba[..., :3] - background[:, None, :])[clean].std())
    # Semilla fija por imagen: el resultado no depende del orden de los argumentos
    filled = background[:, None, :] + np.random.default_rng(7).normal(0, grain, (size, size, 1))

    t = np.clip((dist - RIM_FADE_START) / (RIM_FADE_END - RIM_FADE_START), 0, 1)
    keep = (t * t * (3 - 2 * t))[..., None]
    out = keep * rgba[..., :3] + (1 - keep) * filled
    return Image.fromarray(np.clip(np.round(out), 0, 255).astype(np.uint8), 'RGB'), source.info.get('icc_profile')


if __name__ == '__main__':
    srgb_profile = ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()
    for source_path, output_path in zip(sys.argv[1::2], sys.argv[2::2]):
        image, icc = full_bleed(source_path)
        image.save(output_path, icc_profile=icc or srgb_profile)
        print(output_path, image.size, 'P3' if icc else 'sRGB')
