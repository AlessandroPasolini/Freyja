"""Transformación de trazados de Pixelmator a puntos de diseño absolutos (origen arriba-izquierda, y hacia abajo)."""
from __future__ import annotations

import math

import numpy as np

from .pxd import Layer


def layer_matrix(props: dict) -> tuple[float, ...]:
    """Puntos locales centrados (y-up) → puntos de documento (y-up).
    El ángulo de Pixelmator es horario visual, así que en y-up equivale a rotar −ángulo."""
    px, py = props['position']
    sx, sy = props['scale']
    theta = math.radians(props['angle'])
    c, s = math.cos(theta), math.sin(theta)
    return sx * c, -sx * s, sy * s, sy * c, px, py


def path_commands(layer: Layer, canvas_height: float) -> list[list]:
    props = layer.props
    layer_width_px, layer_height_px = props['shapeSize_px']
    a, b, c, d, tx, ty = layer_matrix(props)

    def to_design(u: float, v: float) -> tuple[float, float]:
        local_x = (u - layer_width_px / 2.0) / 2.0
        local_y = (v - layer_height_px / 2.0) / 2.0
        doc_x = a * local_x + c * local_y + tx
        doc_y = b * local_x + d * local_y + ty
        return doc_x, canvas_height - doc_y

    out = []
    for sub in props['subpaths']:
        if not sub['visible']:
            continue
        shift_x, shift_y = sub['translate']
        size_x, size_y = sub['size_px']
        center_x, center_y = sub['center_px']
        scale_x, scale_y = sub['scale']
        for command in sub['commands']:
            if command[0] == 'E':
                out.append(['Z'])
                continue
            points = []
            for i in range(1, len(command), 2):
                u = (command[i] + shift_x - size_x / 2.0) * scale_x + center_x
                v = (command[i + 1] + shift_y - size_y / 2.0) * scale_y + center_y
                points.extend(to_design(u, v))
            out.append([command[0]] + [round(value, 4) for value in points])
    return out


def bounds(commands: list[list]) -> list[float]:
    xs = [v for c in commands if c[0] != 'Z' for v in c[1::2]]
    ys = [v for c in commands if c[0] != 'Z' for v in c[2::2]]
    return [round(min(xs), 4), round(min(ys), 4), round(max(xs) - min(xs), 4), round(max(ys) - min(ys), 4)]


def flatten(commands: list[list], samples_per_curve: int = 256) -> np.ndarray:
    points, current = [], None
    for command in commands:
        if command[0] in ('M', 'L'):
            current = np.array(command[1:3]); points.append(current)
        elif command[0] == 'C':
            p0, p1, p2, p3 = current, np.array(command[1:3]), np.array(command[3:5]), np.array(command[5:7])
            for t in np.linspace(0, 1, samples_per_curve)[1:]:
                points.append((1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3)
            current = p3
    return np.array(points)


def ray_distance_to_outline(outline: np.ndarray, origin: np.ndarray, angle: float) -> float:
    """Distancia desde `origin` hasta el contorno a lo largo de la dirección radial de `angle`
    (0 = hacia arriba, positivo = hacia la izquierda, coordenadas y-down)."""
    direction = np.array([-math.sin(angle), -math.cos(angle)])
    best = math.inf
    for start, end in zip(outline[:-1], outline[1:]):
        segment = end - start
        matrix = np.array([direction, -segment]).T
        if abs(np.linalg.det(matrix)) < 1e-12:
            continue
        distance, fraction = np.linalg.solve(matrix, start - origin)
        if distance > 0 and -1e-9 <= fraction <= 1 + 1e-9:
            best = min(best, distance)
    return best
