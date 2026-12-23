# Instrucciones para agentes

Freyja es una app de iOS, solo para iPhone y en vertical (iOS 27.2+, SwiftUI + Core Image + Metal), que reproduce sobre la cámara la interfaz de `Design/Cámara copia.pxd`. Antes de cambiar nada, lee [README.md](README.md) y [ARQUITECTURA.md](ARQUITECTURA.md); el segundo tiene el mapa de módulos, los recorridos con sus pruebas, el vocabulario y las [pautas para las siguientes intervenciones](ARQUITECTURA.md#pautas-para-las-siguientes-intervenciones). Para cualquier función nueva de captura, formatos o monitorización, lee también [FREYJA_SPEC.md](FREYJA_SPEC.md): fija el diseño, las capacidades reales, la arquitectura prevista y el plan por fases.

## Antes de dar algo por terminado

```sh
bash Tools/verify.sh boundaries  # límites entre módulos
bash Tools/verify.sh tokens      # los generados coinciden con el .pxd (si está en Design/)
bash Tools/verify.sh test        # pruebas unitarias, de fidelidad y de interfaz
```

- **Sin Xcode** (por ejemplo, en Linux), no se puede compilar ni probar. Dilo en tu respuesta en lugar de darlo por verificado.
- **Si cambias el render,** ejecuta también `calibrate.py metrics` e incluye las cifras.

## Reglas

- **Plataforma.** Solo iOS en iPhone, en vertical. No añadas destinos de iPad, Mac (Catalyst o «Designed for iPhone») ni visionOS, ni APIs exclusivas de macOS; el proyecto fija `SUPPORTED_PLATFORMS = iphoneos iphonesimulator`.
- **Generados.** No edites `Freyja/DesignSystem/Generated/`, `FreyjaTests/Generated/` ni `Design/camera-style-sheet.json`. Cambia en su lugar:
  - `Tools/design-import/freyja_design/recipe.py`;
  - los datos de `freyja_design/data/`;
  - `emit.py`.

  Después ejecuta `generate.py`.
- **Tokens de interacción.** Las curvas, duraciones, escalas al pulsar y límites del selector están en `Freyja/DesignSystem/CameraMotionTokens.swift`. No pongas números mágicos en `Rendering` ni en `Features`.
- **Pareja Swift–Python.** `CameraCompositeRenderer` y los kernels de `CompositeKernels.metal` tienen un espejo exacto en `Tools/design-import/calibration/reference.py`: mismo orden, mismas fórmulas, mismos tokens. Si cambias uno, cambia el otro, regenera (los valores de referencia de las pruebas salen de Python) y mide.
- **Rendimiento.** Una capa nueva del render se compone dentro de una caja (`composeInBox`), nunca con mezclas sueltas sobre la pantalla entera. Una optimización nueva lleva su interruptor en `RenderOptimizations`, apagado hasta que pase el banco. La GPU se mide en un iPhone, no en el simulador.
- **Exposición automática.** No la toques: el autor va a cambiar ese algoritmo.
- **Fidelidad.** No aflojes los límites de las pruebas de fidelidad (`FreyjaTests/Rendering`) sin una medición nueva y un motivo escrito en el propio test.
- **Módulos.** Un módulo solo importa los frameworks y nombra los módulos que permite `Tools/module-access.json`. Si necesitas otro, añádelo con su motivo en `reasons`.
- **Concurrencia.** El target aísla en `MainActor` por defecto.
  - Los tipos de datos puros (tokens, geometría, curvas, estado de escena) son `nonisolated` y `Sendable`.
  - La captura de AVFoundation es `nonisolated` y protege su estado con un cerrojo.
  - Las pruebas que tocan el modelo o el renderer llevan `@MainActor`.
- **Colores y efectos.** Opera siempre sobre sRGB codificado y con alfa premultiplicado. Respeta la regla de fusión: el color de la capa sin recortar y el resultado recortado. Ver «Lógica de composición» en ARQUITECTURA.md.
- **Encendido y apagado.** Todo interruptor es blanco apagado y amarillo (`activeIconColor`) encendido, con el mismo color y el mismo halo que los iconos de la barra superior; no se atenúa para indicar que está apagado. La única excepción es la linterna (rojo). Ver el recorrido 6 en ARQUITECTURA.md.
- **Diseño.** Sigue los .pxd al pie de la letra. Una función nueva va en una superficie que ya existe (hoja, paneles, globo, barra superior); si no cabe, no inventes interfaz: márcalo como pendiente de diseño. Tipografía: SF Pro Display de anchura estándar.
- **Capacidades y captura.** No escribas rangos ni listas por modelo de iPhone: léelos del dispositivo y del formato activos. Nada de la vista previa (LUT, filtros, ayudas) entra en un original. DNG y ProRes RAW no comparten lógica de captura. Sin librerías GPL; evita LGPL (ver FREYJA_SPEC.md §9).
- **Localización.** Todo texto nuevo de interfaz o de VoiceOver va en español en el código y necesita su traducción al inglés y al español en `Freyja/Localizable.xcstrings`; los textos de permisos, en `Freyja/InfoPlist.xcstrings`. No uses `Text(variable)` con un `String` ya resuelto si debe traducirse. Ver «Localización» en ARQUITECTURA.md.
- **Accesibilidad.** Cada control nuevo necesita etiqueta, identificador `camera.<control>` y una zona táctil de al menos 44 pt. Cualquier movimiento nuevo debe tener alternativa con «Reducir movimiento».
- **Estilo.** Usa nombres descriptivos y sin abreviaturas. Comenta solo el porqué de las decisiones que no se deducen del código. Los identificadores van en inglés; comentarios, documentación y textos de interfaz, en español.
- **Git.** No hagas commits ni pushes salvo que te lo pidan. El .pxd no se versiona.

## Límites conocidos

- El light leak del obturador es un equivalente medido del preset propietario de Pixelmator, no su algoritmo. Es la región con más error.
- La fidelidad se mide a 2× contra un HEIC con compresión. Por debajo de unos 2,8/255 de error RMS, la diferencia ya es ruido del propio render de referencia.
