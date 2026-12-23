// Kernels de Core Image en Metal, con [[stitchable]]: se compilan como Metal normal y solo se enlazan con
// MTLLINKER_FLAGS = -framework CoreImage. Sustituye a -fcikernel / -cikernel, la vía anterior, que Xcode marca como obsoleta.
// En el simulador se enlazan sin -framework CoreImage (MTLLINKER_FLAGS[sdk=iphonesimulator*] vacío): desde iOS 27.3 su Core
// Image rechaza los metallib que enlazan la biblioteca dinámica («not supported on this GPU») y resuelve los kernels sin ella.
// Todas las operaciones trabajan sobre valores sRGB codificados (el CIContext usa extendedSRGB como espacio de trabajo).
#include <CoreImage/CoreImage.h>
using namespace metal;

namespace {
    float luminance(float3 c) { return 0.3 * c.r + 0.59 * c.g + 0.11 * c.b; }

    // ClipColor / SetLum de la especificación W3C de modos no separables
    float3 clipColor(float3 c) {
        float l = luminance(c);
        float n = min(c.r, min(c.g, c.b));
        float x = max(c.r, max(c.g, c.b));
        if (n < 0.0) { c = l + (c - l) * l / max(l - n, 1e-6); }
        if (x > 1.0) { c = l + (c - l) * (1.0 - l) / max(x - l, 1e-6); }
        return c;
    }

    float3 setLuminance(float3 c, float l) { return clipColor(c + (l - luminance(c))); }

    float unitSmoothstep(float t) {
        t = clamp(t, 0.0, 1.0);
        return t * t * (3.0 - 2.0 * t);
    }

    float gridValue(float3 row0, float3 row1, float3 row2, float3 row3, int row, int column) {
        float3 values = row == 0 ? row0 : (row == 1 ? row1 : (row == 2 ? row2 : row3));
        return values[column];
    }

    // Campo bilineal sobre una rejilla de 3 × 4 puntos que cubre bounds (x, y, ancho, alto); fuera se prolonga el borde
    float bilinearGrid(float2 position, float4 bounds, float3 row0, float3 row1, float3 row2, float3 row3) {
        float u = clamp((position.x - bounds.x) / bounds.z, 0.0, 1.0) * 2.0;
        float v = clamp((position.y - bounds.y) / bounds.w, 0.0, 1.0) * 3.0;
        int column = min(int(floor(u)), 1);
        int row = min(int(floor(v)), 2);
        float fu = u - float(column), fv = v - float(row);
        return gridValue(row0, row1, row2, row3, row, column) * (1.0 - fu) * (1.0 - fv)
             + gridValue(row0, row1, row2, row3, row, column + 1) * fu * (1.0 - fv)
             + gridValue(row0, row1, row2, row3, row + 1, column) * (1.0 - fu) * fv
             + gridValue(row0, row1, row2, row3, row + 1, column + 1) * fu * fv;
    }

    // Coordenada del píxel destino en puntos de diseño (y hacia abajo)
    float2 designPoint(float2 pixel, float pointsPerPixel, float canvasHeightPoints) {
        return float2(pixel.x * pointsPerPixel, canvasHeightPoints - pixel.y * pointsPerPixel);
    }
}

extern "C" {
namespace coreimage {

    // Capa (premultiplicada) sobre base opaca: (1−a)·Cb + a·clamp(B(Cb, Cs)). Cs no se recorta: la exposición puede superar 1.
    [[stitchable]] float4 blendLayer(sample_t base, sample_t layer, float opacity, float mode) {
        float alpha = clamp(layer.a, 0.0, 1.0) * opacity;
        float3 source = max(layer.rgb / max(layer.a, 1e-5), 0.0);
        float3 backdrop = base.rgb;
        float3 mixed;
        if (mode < 0.5) {
            mixed = source;
        } else if (mode < 1.5) {
            mixed = 1.0 - (1.0 - backdrop) * (1.0 - source);
        } else if (mode < 2.5) {
            float3 low = 2.0 * backdrop * source;
            float3 high = 1.0 - 2.0 * (1.0 - backdrop) * (1.0 - source);
            mixed = select(high, low, backdrop <= 0.5);
        } else {
            mixed = setLuminance(backdrop, luminance(source));
        }
        mixed = clamp(mixed, 0.0, 1.0);
        return float4(mix(backdrop, mixed, alpha), base.a);
    }

    // Multiplicación por componente sobre valores premultiplicados (tinte, exposición, opacidad)
    [[stitchable]] float4 scalePremultiplied(sample_t image, float4 factor) {
        return image * factor;
    }

    // Forma "max" de CIBloom medida en el documento
    [[stitchable]] float4 bloomMax(sample_t image, sample_t blurred, float intensity) {
        return image + intensity * (max(image, blurred) - image);
    }

    [[stitchable]] float4 sourceOver(sample_t base, sample_t layer) {
        return layer + base * (1.0 - layer.a);
    }

    [[stitchable]] float4 mixByCoverage(sample_t below, sample_t above, sample_t coverage, float scale) {
        return mix(below, above, clamp(coverage.a * scale, 0.0, 1.0));
    }

    // Acumulador escalar en rgb: acc·(1 − cobertura·escala)
    [[stitchable]] float4 multiplyByInverseCoverage(sample_t accumulator, sample_t coverage, float scale) {
        float keep = 1.0 - clamp(coverage.a * scale, 0.0, 1.0);
        return float4(accumulator.rgb * keep, accumulator.a);
    }

    // Grupo "UI": negro opaco (opaqueKeep), negro al % del grupo 1 y copia desenfocada recortada por ese mismo alfa
    [[stitchable]] float4 frostedComposite(sample_t background, sample_t frosted, sample_t opaqueKeep, sample_t clipKeep) {
        float keep = clipKeep.r;
        float3 color = background.rgb * opaqueKeep.r * keep * keep + frosted.rgb * (1.0 - keep);
        return float4(color, 1.0);
    }

    // Cúpula: desenfoque · 2^EV · ganancia de foco (CISpotLight sobre normal (0,0,1)), mezclado por la máscara
    [[stitchable]] float4 domeLight(sample_t base, sample_t blurred, sample_t mask, float exposureFactor,
                     float3 lightPosition, float3 spotDirection, float concentration, float gain,
                     float pointsPerPixel, float canvasHeightPoints, destination dest) {
        float2 designPosition = designPoint(dest.coord(), pointsPerPixel, canvasHeightPoints);
        float3 toLight = normalize(float3(lightPosition.xy - designPosition, lightPosition.z));
        float cosine = max(0.0, -dot(toLight, spotDirection));
        float spot = gain * pow(cosine, concentration) * toLight.z;
        float3 lit = clamp(blurred.rgb * exposureFactor * spot, 0.0, 1.0);
        return float4(mix(base.rgb, lit, clamp(mask.a, 0.0, 1.0)), base.a);
    }

    // Velo negro con máscara degradada (mezcla lineal/smoothstep medida) recortada por la forma
    [[stitchable]] float4 scrimDarken(sample_t image, sample_t coverage, float minY, float height, float opacity, float smoothness,
                       float opaqueAtTop, float pointsPerPixel, float canvasHeightPoints, destination dest) {
        float2 designPosition = designPoint(dest.coord(), pointsPerPixel, canvasHeightPoints);
        float t = clamp((designPosition.y - minY) / height, 0.0, 1.0);
        if (opaqueAtTop > 0.5) { t = 1.0 - t; }
        float eased = t + smoothness * (unitSmoothstep(t) - t);
        float alpha = clamp(coverage.a, 0.0, 1.0) * opacity * eased;
        return float4(image.rgb * (1.0 - alpha), image.a);
    }

    // Máscara de tilt-shift (0 enfocado → 1 desenfoque máximo)
    [[stitchable]] float4 tiltShiftMask(float2 center, float focusSize, float transition, float isRadial, float2 lineNormal,
                         float pointsPerPixel, float canvasHeightPoints, destination dest) {
        float2 designPosition = designPoint(dest.coord(), pointsPerPixel, canvasHeightPoints);
        float separation = isRadial > 0.5 ? length(designPosition - center) : abs(dot(designPosition - center, lineNormal));
        float amount = unitSmoothstep((separation - focusSize * (1.0 - transition)) / max(focusSize * transition, 1e-6));
        return float4(amount, amount, amount, 1.0);
    }

    // Un paso del desenfoque variable: interpolación lineal por tramos entre niveles de sigma uniformes
    [[stitchable]] float4 variableBlurStep(sample_t accumulator, sample_t level, sample_t mask, float levelIndex, float levelCount) {
        float weight = clamp(mask.r * levelCount - (levelIndex - 1.0), 0.0, 1.0);
        return mix(accumulator, level, weight);
    }

    [[stitchable]] float4 multiplyByTintMasked(sample_t image, sample_t tint, sample_t mask) {
        float3 tinted = image.rgb * tint.rgb;
        return float4(mix(image.rgb, tinted, clamp(mask.a, 0.0, 1.0)), image.a);
    }

    // Panel de la hoja de ajustes (equivalente medido): gris = desplazamiento + ganancia · luminancia de la base,
    // mezclado por la cobertura del panel. placement = (ancla x, ancla y, escala, desplazamiento y), en puntos: los campos
    // siguen a la hoja cuando baja con el arrastre y cuando crece desde la píldora. Con (·, ·, 1, 0) es la hoja en su sitio.
    [[stitchable]] float4 settingsPanel(sample_t base, sample_t coverage, float opacity, float4 bounds,
                         float3 offset0, float3 offset1, float3 offset2, float3 offset3,
                         float3 gain0, float3 gain1, float3 gain2, float3 gain3,
                         float4 placement, float pointsPerPixel, float canvasHeightPoints, destination dest) {
        float2 placed = designPoint(dest.coord(), pointsPerPixel, canvasHeightPoints);
        float2 designPosition = placement.xy + (placed - placement.xy) / max(placement.z, 0.0001) - float2(0.0, placement.w);
        float offset = bilinearGrid(designPosition, bounds, offset0, offset1, offset2, offset3);
        float gain = bilinearGrid(designPosition, bounds, gain0, gain1, gain2, gain3);
        float gray = clamp(offset + gain * luminance(base.rgb), 0.0, 1.0);
        return float4(mix(base.rgb, float3(gray), clamp(coverage.a * opacity, 0.0, 1.0)), base.a);
    }

    // Recorta una capa premultiplicada por la cobertura de una forma
    [[stitchable]] float4 maskByCoverage(sample_t image, sample_t coverage) {
        return image * clamp(coverage.a, 0.0, 1.0);
    }

    // Densidad de máscara de Pixelmator: fuera de la forma conserva 1 − densidad
    [[stitchable]] float4 applyMaskDensity(sample_t image, sample_t coverage, float density) {
        return image * (1.0 - density * (1.0 - clamp(coverage.a, 0.0, 1.0)));
    }
}
}
