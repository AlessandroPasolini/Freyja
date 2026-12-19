# FREYJA_SPEC · Documento maestro

> **Para quien lo lea (humano o Claude sin contexto).** Este archivo es autocontenido. Describe la app Freyja tal como está hoy, fija las reglas de diseño que no se pueden romper, clasifica cada formato, códec y función que se ha pedido, y propone una reorganización modular con un plan por fases. No contiene código de la app. Donde un dato depende de la actualidad se indica la fuente y su grado de verificación.
>
> Fecha de redacción: 15 de diciembre de 2026. Base: código de `Freyja/` (estado sin commitear sobre el commit `bb1ad0d Initial Commit`), `README.md`, `ARQUITECTURA.md`, `AGENTS.md`, los .pxd y las capturas de diseño.

**Leyenda de verificación**

| Marca | Significado |
| --- | --- |
| ✅ | Verificado en fuente primaria (Apple) o en el propio código. |
| 🟡 | Verificado solo en fuente secundaria (prensa, blog de terceros). Comprobar contra el SDK antes de implementar. |
| ❓ | No verificable hoy. Hipótesis de trabajo. |

---

## 0. Resumen en diez líneas

1. Freyja es una app de cámara para iPhone, vertical, iOS 27.2+, SwiftUI + Core Image + Metal, con una interfaz que replica al píxel unos documentos de Pixelmator Pro.
2. La interfaz y la arquitectura base existen y están medidas (fidelidad RMS frente al render de Pixelmator). La captura es todavía básica: foto HEIF/JPEG y vídeo grabado desde los fotogramas de la vista previa.
3. Todos los paneles de parámetros (obturación, WB, ISO, profundidad, tinte, EV, apertura) ya existen como interfaz, **pero la captura no lee ninguno**.
4. **Regla de diseño:** se sigue el diseño actual al pie de la letra. Ninguna función nueva inventa pantallas; se coloca en las superficies que ya existen (hoja 3 × 3, paneles de parámetro, globo de ajustes de captura, barra superior). Lo que no quepa se marca «pendiente de diseño en .pxd».
5. **Tres decisiones de arquitectura obligatorias:** detección dinámica de capacidades; monitorización separada de captura; RAW de foto (DNG) separado de RAW de cine (ProRes RAW).
6. El vídeo actual viola la separación monitorización/captura (graba fotogramas BGRA 8 bit de la vista previa, con filtro). Es el primer cambio estructural.
7. iPhone 18 Pro tiene apertura física variable f/1.48–f/4 solo en la cámara principal (🟡). El catálogo actual simula la apertura como efecto de profundidad: hay que separar ambos conceptos.
8. Formatos: lo nativo (HEIF, JPEG, DNG, ProRAW, HEVC, H.264, ProRes, ProRes RAW, AAC, ALAC, LPCM, FLAC) primero; lo de software con licencia permisiva (JPEG XL, AVIF, WebP, OpenEXR, TIFF/BigTIFF, Matroska/WebM, FFV1, Opus) como exportación; lo propietario sin soporte nativo (DNxHR) como investigación; el resto, descartado.
9. Plan por fases F0–F8, empezando por sanear la documentación y crear el módulo de capacidades.
10. La sección 17 lista preguntas abiertas que el autor debe decidir.

---

## 1. Estado actual del proyecto (diciembre 2026)

### 1.1 Plataforma y reglas vigentes (de `AGENTS.md`)

- Solo iPhone, solo vertical. `SUPPORTED_PLATFORMS = iphoneos iphonesimulator`. Nada de iPad, Mac, visionOS.
- iOS 27.2+, Xcode 27.2+. El target aísla en `MainActor` por defecto; tipos de datos puros `nonisolated` y `Sendable`; la captura AVFoundation es `nonisolated` con cerrojo.
- Monolito modular: cada carpeta de `Freyja/` es un módulo; `Tools/module-access.json` fija qué frameworks importa cada uno y a qué módulos puede nombrar; `bash Tools/verify.sh boundaries` lo comprueba.
- Archivos generados (no editar a mano): `Freyja/DesignSystem/Generated/`, `FreyjaTests/Generated/`, `Design/camera-style-sheet.json`. Se cambian en `Tools/design-import/` y se regenera.
- Pareja Swift–Python: `CameraCompositeRenderer` + `CompositeKernels.metal` ⇄ `Tools/design-import/calibration/reference.py`. Un cambio en uno exige el mismo en el otro y una nueva medición.
- Fidelidad: no se aflojan los límites de `FreyjaTests/Rendering` sin medición y motivo escrito.
- Localización: textos en español en el código, traducción es/en en `Localizable.xcstrings`; permisos en `InfoPlist.xcstrings`.
- Accesibilidad: etiqueta, identificador `camera.<control>`, zona táctil ≥ 44 pt, alternativa con «Reducir movimiento».
- Estilo: nombres descriptivos sin abreviaturas; identificadores en inglés; comentarios, docs y UI en español; comentar solo el porqué.
- Git: no hacer commits ni pushes salvo petición. Los .pxd no se versionan.

### 1.2 Módulos actuales

| Módulo | Responsabilidad | Usa |
| --- | --- | --- |
| `App` | Entrada; elige fondo según argumento de lanzamiento (`-FreyjaBackground none`). | Features/Camera, Capture |
| `Features/Camera` | Pantalla, gestos, estado de interacción (`CameraInteractionModel`), paneles, popover. | DesignSystem, Motion, Rendering, Capture |
| `Rendering` | Composición Core Image + kernels Metal; `MetalCompositeView` a 60 fps; `PreparedScene` hornea lo estático. | DesignSystem, Capture |
| `Capture` | `CameraFeedSource` (sesión AVFoundation, foto, vídeo con `MovieRecorder`, zoom, flash, Live Photo), guardado en Fotos, miniatura de galería, `LocationTagger`. | DesignSystem |
| `DesignSystem` | Tokens generados, `CameraMotionTokens`, catálogo de controles, `ParameterCatalog`, `DesignGrid`, geometrías. | Motion |
| `Motion` | Curvas temporales y valores animados. | — |

Herramientas: `Tools/design-import` (lee .pxd, genera tokens, calibra), `Tools/verify.sh`, `Tools/check_boundaries.py`, `Tools/app-icon`.

### 1.3 Captura: lo que hace hoy el código (✅ leído en `CameraFeedSource.swift`)

| Aspecto | Implementación actual | Problema frente a los requisitos |
| --- | --- | --- |
| Dispositivo | Cámara virtual con más lentes (triple > doble gran angular > doble > gran angular). | Bayer RAW y el control fino de exposición/enfoque por lente exigen poder trabajar sobre la cámara física (❓ confirmar restricciones de RAW en dispositivos virtuales con el SDK 27). |
| Preset | `.photo` en foto, `.high` en vídeo. | No se elige `activeFormat`: imposible fijar resolución, fps, espacio de color (Log) ni rangos ISO/exposición. |
| Foto | `AVCapturePhotoOutput`, HEVC si está disponible, `maxPhotoQualityPrioritization = .quality`, Live Photo, flash. Filtro y recorte reescriben la foto (`PhotoLook`). | Sin RAW, sin ProRAW, sin control manual. Con `.quality` el sistema fusiona: no hay modo No-Fusion. |
| Vídeo | `AVAssetWriter` (.mov) alimentado con los **fotogramas BGRA 8 bit de la vista previa** (`AVCaptureVideoDataOutput`), recortados y filtrados por `VideoFrameProcessor`. | Viola la separación monitorización/captura; pierde 10 bit, HDR y Log; el filtro estético se «hornea» en el máster. |
| Audio | `AVCaptureAudioDataOutput` → writer, con ajustes recomendados. | Sin niveles, ganancia, formato ni monitorización. |
| Guardado | Siempre en Fotos (`PHPhotoLibrary`). | Sin destino a archivos, SSD externo, hashes ni sidecars. |
| Ajustes de usuario | `CaptureSettings` (formato RAW/HEIF/JPEG, contenedor DNG/HEIC/JPEG, compresión 0,86, ubicación), `ShutterSettings`, `ParameterPanels`. | Ninguno se aplica a la captura. «Contenedor» mezcla contenedor y formato. |

---

## 2. El diseño actual — se sigue al pie de la letra

### 2.1 Fuentes de verdad

| Documento | Contenido | Generado en |
| --- | --- | --- |
| `Design/Cámara copia.pxd` | Pantalla principal, 68 capas, lienzo 720 × 1560 pt (1440 × 3120 px), pensado en horizontal (iconos girados 90°). | `CameraStyleSheet.swift`, `CameraShapePaths.swift` |
| `Design/CámaraMenú.pxd` (también en la carpeta compartida del proyecto) | Hoja de ajustes 3 × 3 sobre captura aplanada a 1,4×. | `SettingsSheetStyleSheet.swift` |
| `Design/Ajustes.pxd` (capturas `Ajustes.png`, `Ajustes 2.png`) | Globo «Ajustes de captura», 864 × 864 pt de documento. | `CaptureSettingsStyleSheet.swift` |
| `Design/grabar.pxd` | Botón de grabar. | `RecordButton.imageset` |
| `popover_tira.jpg` | Referencia de estados del globo: HEIF/HEIC, menú desplegado, RAW con compresión desactivada. | — |
| **Diseño v2** · carpeta `Freyja Pantallas` (copiada a `Design/v2/`, sin versionar) | Main, MainZoom, Menu, Configs, Contextual, Filters, Formats, Record, Recording, NoCamera. Lienzo 2268 × 4914 px. **Donde difiera del v1, manda el v2** (§2.5). | `DesignV2StyleSheet.swift` (copia en `Design/v2/`; capas nombradas por id en `freyja_design/v2.py`) |

Los valores visuales **no se escriben a mano**: salen del .pxd vía generador. Las decisiones de interacción que no están en el documento viven en `CameraMotionTokens.swift`.

### 2.2 Anatomía de la pantalla (no cambiar)

> Anatomía del diseño v1. El v2 cambia el zoom, la hoja de ajustes, el panel de parámetro y añade los paneles contextuales: ver §2.5.

De arriba abajo:

1. **Barra superior** (cristal esmerilado): cinco iconos cíclicos — filtros, cuadrícula (ninguna, 3 × 3, 5 × 5, áurea), proporción (11, de menos a más alta: 4:3, 1,37:1, 1,43:1, 16:10, φ, 16:9, 1,85:1, 2,21:1, 2,35:1, 2,59:1, 4:5), flash (apagado, auto, al disparar, linterna), Live Photo.
2. **Toma**: la imagen de cámara; barras que crecen o encogen según la proporción; cuadrícula en SwiftUI.
3. **Cúpula** del selector de lente con escala de zoom (0,5× 13 mm, 1× 24 mm, 2× 48 mm, tele), puntero amarillo fijo, lectura «2× 48 mm».
4. **Barra inferior**: botón izquierdo «Ajustes de captura» (abre el globo), obturador (en vídeo se funde con el botón de grabar), botón de la hoja de ajustes; debajo, galería (última foto), píldora Foto/Vídeo (Picker segmentado) y cambio de cámara.
5. **Hoja de ajustes** (crece desde la píldora): rejilla 3 × 3 de opciones —Obturación, Balance de blancos, ISO, Profundidad, Tinte, Compensación, Apertura, Macro (interruptor), Nivel (interruptor)—. Cada opción abre un **panel de parámetro** en la barra inferior.
6. **Panel de parámetro** (`ParameterPanelLayout`, sobre `DesignGrid` de 3 × 3 celdas de 7 × 7 módulos = 21 × 21): arriba volver · título · reiniciar; en medio valor grande, − escala +, extremos; abajo candado y cápsulas (modos/referencias). Fondo negro o velo sobre la toma; halo negro en textos.
7. **Globo «Ajustes de captura»**: título, filas `Menu` Formato / Contenedor / **Opción extra** (reservada), sección Compresión con deslizador de 10 marcas; desactivada y atenuada con RAW.

### 2.3 Reglas visuales y de interacción invariables

| Regla | Detalle |
| --- | --- |
| Encendido/apagado | Todo interruptor: **blanco apagado, amarillo (`activeIconColor`) encendido**, mismo halo que los iconos superiores. Nunca se atenúa para indicar apagado. Única excepción: linterna en **rojo** (`warningIconColor`). |
| Pulsación | Botones de cristal escalan; obturador se oscurece sin cambiar tamaño; iconos superiores se oscurecen. |
| Hápticos (ligeros, uno por gesto) | Tocar control: impacto suave (`touchDownHaptic`). Disparo: rígido (`shutterHaptic`). Foto/Vídeo, umbral de hoja, cambios de menú, marcas de escala, lentes del zoom, modos del panel: tic de selección. Bloquear: rígido; desbloquear: suave. Todos en `CameraMotionTokens` como `HapticToken`. |
| Movimiento | Toda animación tiene alternativa por fundido con «Reducir movimiento». Curvas y duraciones solo en `CameraMotionTokens`; sin números mágicos. |
| Composición de color | Siempre sRGB codificado y alfa premultiplicado; fusión `(1 − a)·Cb + a·clamp(B(Cb, Cs))`. |
| Maquetación de paneles | Todo elemento en módulos (o medios módulos) de la rejilla 21 × 21; nunca en puntos sueltos. |
| Tipografía | Fuente del sistema, **SF Pro Display de anchura estándar** (decidido por el autor el 15/12/2026; coincide con la medición del .pxd). No la condensada. |
| UX | Sobria. Una cámara profesional no es profesional por tener cuarenta botones visibles: controles secundarios en hoja/paneles/globo. |

### 2.4 Cómo encajan las funciones nuevas en el diseño existente (sin inventar pantallas)

| Función nueva | Superficie existente donde vive | Estado |
| --- | --- | --- |
| ISO, obturación, WB, tinte, EV, enfoque, apertura física | Paneles de parámetro ya existentes (hoja 3 × 3). | Diseño listo; falta conectar a la cámara. |
| Formato y contenedor de foto/vídeo, códec, bits | Filas Formato y Contenedor del globo. | Listo; ampliar opciones de menú. |
| Nivel No-Fusion, perfil de color (Rec.709/Log/Log 2/HLG), resolución/fps | **Opción extra** del globo, contextual. | Decidido (A5): puede haber varias; se recorren con un deslizador vertical. |
| Macro, nivel | Interruptores ya existentes. | Listo. |
| Modos P/A/S/M | Cápsulas del panel (Auto/manual por parámetro) — el modo resulta de qué parámetros están en Auto. | Ver §6.4; sin pantalla nueva. |
| Herramientas de monitorización (histograma, waveform, zebra, peaking, false color…) | **Paneles contextuales** del v2 (Main 1/2, Special 1/2); zebra como interruptor en Menu. | Decidido (§2.5). Faltan los dibujos de cada herramienta. |
| Perfiles PHOTO / CINEMA / PRESS y su «control principal» | Segmentado **Photo · Cinema · Press** de Menu (v2). | Decidido (§2.5). Nombres provisionales. |
| Metadatos IPTC de prensa | **No hay superficie** (formulario). | Pendiente de diseño (Q4). |
| Almacenamiento externo, térmico, frames perdidos | Contador de grabación existente encima de la barra inferior (parcial). | Ampliación pendiente de diseño. |

### 2.5 Diseño v2 (diciembre 2026): decisiones del autor

Respuestas del autor del 17 y 18/12/2026. Las capas del v2 aún tienen nombres genéricos («Agrupar», «Trazado copia 8»); hay que nombrarlas antes de generar tokens.

| Pantalla | Decisión |
| --- | --- |
| Iconos | Se borraron para simplificar y modularizar, **no** es una decisión estructural: la barra superior conserva todas sus funciones (filtros, cuadrícula, proporción, flash, Live). El autor evita los iconos siempre que puede. Donde queden glifos, todos ocupan el mismo cuadrado (mismo lado mayor, centrados). |
| Main | La píldora inferior está vacía solo por simplificar: sigue alternando **Foto / Vídeo**. Arriba a la izquierda, ajustes de captura (formato y contenedor). Arriba a la derecha, Menu. Abajo, galería, píldora y cambio de cámara. Filters se abre desde la barra superior. |
| Zoom (MainZoom) | Rueda esqueuomórfica que gira como el anillo de un objetivo, de 0,5× a 10×, no lineal: cada duplicación (0,5 → 1 → 2 → 4 → 8 → 10) gira lo mismo. Responde a pellizco y arrastre; los pasos se generan por código. Se oculta sola con la barra inferior, con curva *ease*. Sustituye a la cúpula del v1. |
| Menu | Hoja 3 × 3 sin iconos, con un segmentado **Photo · Cinema · Press** (nombres provisionales). Son **perfiles para guardar ajustes**, independientes de Foto/Vídeo. Aloja el interruptor de Zebra. **No se limita a nueve opciones** (autor, 18/12/2026): se desplaza en vertical por filas de tres y Zebra es la décima. |
| Config (panel de parámetro genérico) | «‹» arriba a la izquierda vuelve. El botón de arriba a la derecha normalmente **fija** el valor, pero no siempre (depende del parámetro). Doble toque sobre el slider central de barras: reinicia el valor. El título muestra el valor mientras se mueve el slider y vuelve al título al soltar; tocarlo deja solo el valor. El segmentado muestra modos automáticos y referencias «sistemáticas», y puede cambiar qué parámetro gobierna el slider (p. ej. enfoque → exposición → apertura). **No crece** con tres o más opciones: desplaza los textos, oculta el anterior y muestra el siguiente. Abajo, dos botones redondos y un segmentado Photo · Cinema. Botones, slider y segmentado son modulares. |
| Contextual | Cuatro huecos modulares: Main 1 y 2 (oscuros) y Special 1 y 2 (cristal claro). Sin sitio fijo: cada herramienta aparece mientras ajustas algo relacionado (histograma con la exposición, lupa con el enfoque) y se mantiene con un icono de **fijar**. Un Special nunca ocupa un hueco Main ni al revés. |
| Histograma | Estilo de la referencia del autor (barras gruesas, colores diferenciados), con **todos los canales en un solo gráfico**: R, G y B superpuestos más la luminancia. |
| Zebra | Solo función: interruptor en Menu (blanco apagado, amarillo encendido) y umbral en su Config. Sobre la imagen solo se dibuja el patrón. Sus opciones usan la disposición nativa de iOS. |
| Filters | Carrusel y título; los huecos blancos son marcadores de posición. «Personalizar», sin función por ahora. |
| Formats | Globo con la cola ya ajustada. Filas Formato y Contenedor (p. ej. JPEG · .jpg). **Opción extra contextual** (A5): solo con los formatos o códecs que la necesitan (JPEG → compresión al 90 %); si hay varias, se recorren con un deslizador vertical. |
| Record / Recording | Obturador rojo; detener es un cuadrado con anillo; pausa a la izquierda; el tiempo va en la píldora. |
| NoCamera | Versión nueva del autor: «Freyja necesita la cámara», lista de permisos opcionales (micrófono, galería, ubicación para metadatos) y «Abrir Ajustes». Ver «Permisos» abajo. |
| A criterio de Claude | Pantalla de **enfoque** (Focus), **HUD de grabación de Cinema**, y Zebra con sus opciones en disposición nativa de iOS. |

**Permisos.** Al arrancar se piden, uno tras otro, cámara, micrófono y lectura de Fotos (decisión del autor, 18/12/2026). Solo la cámara es obligatoria y es lo único que bloquea el arranque. Con lectura de Fotos (total o limitada), la miniatura de la galería muestra el último elemento de la fototeca; sin ella, la última captura propia. Guardar usa el permiso «solo añadir» (`NSPhotoLibraryAddUsageDescription`) si no hay lectura; si se deniega, la captura se guarda en la carpeta de la app en Archivos y se avisa. Sin micrófono, los vídeos se graban sin sonido. La ubicación se pide al activar los metadatos de lugar.

**Camera Control (A6).** Pulsar dispara. Deslizar sobre el sensor hace zoom. Si hay un parámetro en edición, deslizar mueve ese control.

---

## 3. Partes desactualizadas (código y documentación)

Estado al 15/12/2026: D1–D5, D15 y D16 ya están corregidos en `ARQUITECTURA.md`, `README.md` y `AGENTS.md` (que además enlazan este documento). El resto se corrige en las fases indicadas en `ARQUITECTURA.md` → «Estado de la captura».

| # | Dónde | Qué está mal | Corrección |
| --- | --- | --- | --- |
| D1 | `ARQUITECTURA.md` recorrido 12 | Cita `ShutterPanel.swift`, `ShutterPanelLayout` y `ShutterPanelInteractionTests`, que no existen. | Ahora son `ParameterPanel.swift`, `ParameterPanels.swift`, `ParameterPanelLayout` (en `ParameterCatalog.swift`) y `ParameterPanelInteractionTests`. Reescribir como «Recorrido: paneles de parámetro» genérico. |
| D2 | `ARQUITECTURA.md` recorrido 6 (tabla) y README | Opciones 2–7 «Sin panel todavía». | Todas tienen panel (`ParameterPanels`): WB, ISO, Profundidad (AF-S/AF-C/manual), Tinte, EV, Apertura. Ninguno afecta a la captura. |
| D3 | `ARQUITECTURA.md` recorrido 1 | Enlaza `CameraFeedSource` a `BackgroundSources.swift`. | Está en `CameraFeedSource.swift`. |
| D4 | `ARQUITECTURA.md` | Recorridos en orden 1, 2, 3, 7, 8, 6, 12, 9, 11, 10, 4, 5. | Renumerar en orden de lectura. |
| D5 | `ARQUITECTURA.md` «Organización de las pruebas» | Lista `ShutterPanelInteractionTests`; falta `ParameterPanelInteractionTests`. | Actualizar tabla. |
| D6 | `ParameterCatalog.apertures` | f/1,4–f/16 como «apertura simulada del efecto de profundidad». | Contradice el requisito: apertura física y desenfoque computacional son cosas distintas. Ver §6.3. |
| D7 | `ParameterCatalog.iso` | Lista fija 25–6400. | Rango desde `activeFormat.minISO/maxISO`. La lista solo da los pasos (tercios) recortados al rango. |
| D8 | `ParameterCatalog.focusDistances` | Escala en metros (∞ … 0,1 m). | AVFoundation da `lensPosition` normalizada 0–1 sin escala métrica universal. Mostrar posición; metros solo como estimación marcada (§7.4). |
| D9 | `ParameterCatalog` WB | 2000–10000 K y tres referencias (5600, 6500, 3200). | Siete presets del requisito (§8.1) y límites desde `maxWhiteBalanceGain`. |
| D10 | Opción «Profundidad» | Nombre y glifo `f.cursive` sugieren profundidad de campo, pero el panel controla la distancia de enfoque. | Renombrar semánticamente a «Enfoque» (el diseño muestra «LIVE» como marcador, el texto viene del código) — Q5. |
| D11 | `ShutterSettings` / panel | Bulb presentado como modo real. | Bulb solo como captura computacional por acumulación, rotulado como tal (§6.1). |
| D12 | `CaptureSettings.CaptureContainer` | DNG/HEIC/JPEG son formatos de archivo, no contenedores. | Modelo nuevo de formato/contenedor (§9.5). |
| D13 | `CameraFeedSource` vídeo | Graba la vista previa (8 bit, filtrada). | Pipeline de cine separado (§5.2). |
| D14 | `CameraFeedSource` foto | Filtro estético reescribe el original. | El original nunca se modifica; el filtro genera un derivado o solo afecta a Processed (§11.2). |
| D15 | `README.md` | Describe solo el panel de obturación y ajustes «sin efecto». | Actualizar tras F1. |
| D16 | Memoria del proyecto / docs | Tipografía condensada vs. estándar. | Resuelto: estándar. |
| D17 | Proyecto Xcode | `SWIFT_VERSION = 5.0` con aislamiento por defecto en `MainActor`. | ❓ Verificar si se pretende modo Swift 6; la concurrencia estricta conviene para la captura. |
| D18 | Git | Un solo commit inicial; casi todo el trabajo está sin commitear (archivos `A`/`??`, borrados de plantilla). | Commit de saneamiento antes de F1 (lo decide el autor). |

---

## 4. Capacidades reales de iOS y del hardware (verificación de actualidad)

### 4.1 Datos verificados

| Dato | Estado | Fuente |
| --- | --- | --- |
| iPhone 18 Pro / Pro Max: apertura variable **f/1.48, f/1.8, f/2.8, f/4** (seis láminas), **solo en la cámara principal Fusion 48 MP 24 mm**. Ultra gran angular (13 mm f/2.2), teleobjetivo (f/2.8) y frontal fijos. El recorte 2× usa la principal con la apertura elegida. | 🟡 (coinciden tres medios y ProCamera) | [MacObserver](https://www.macobserver.com/tips/round-ups/iphone-18-pro-variable-aperture-one-lens-shot-list-four-stops/), [AppleInsider](https://appleinsider.com/articles/26/09/09/iphone-18-pros-variable-aperture-is-incredible-but-looks-real-fragile), [ProCamera](https://procamera-app.com/en/blog/one-week-with-the-new-iphone-18-pro-exploring-variable-aperture-with-procamera-v27-0/) |
| API de apertura (iOS 27): en `AVCaptureDevice.Format`: `minLensAperture`, `maxLensAperture`, `recommendedLensApertureStops`, `supportsExposureModeCustom(lensAperture:duration:iso:)`; en el dispositivo: `setExposureModeCustom(lensAperture:duration:iso:completionHandler:)`, `lensAperture` (posición real). Prioridad a apertura = apertura fija + `autoExposureDuration` + `autoISO`. | 🟡 (blog de terceros, compilado contra SDK 27, no probado en dispositivo) | [theswift.dev](https://www.theswift.dev/posts/add-aperture-priority-controls-for-iphone-18-pro/) |
| Terceros pueden controlar la apertura. | 🟡 | ProCamera v27, AppleInsider |
| iPhone 17 Pro: primeros smartphones con **ProRes RAW**; **Apple Log 2** en ProRes o HEVC; **genlock** con API para terceros; **open gate**; timecode (hora del día, record run, externo). | ✅ | [Apple Newsroom, Final Cut Camera 2.0](https://www.apple.com/in/newsroom/2025/09/apple-announces-final-cut-camera-2-0/) |
| APIs iOS 26: `AVCaptureColorSpace.appleLog2`; códecs `AVVideoCodecType.appleProResRAW` / `appleProResRAWHQ`; `videoFrameDurationLocked`; `AVExternalSyncDevice` + `followExternalSyncDevice`; `AVCaptureTimecodeGenerator`; estabilización `lowLatency`; valores WB predefinidos (`…TemperatureAndTintValuesTungsten/Fluorescent/Daylight/Cloudy/Shadow`); claves de metadatos QuickTime de cámara (iris, ISO, obturación, WB). | ✅ parcial (diff del SDK; parte de la lista proviene de resumen) | [dotnet/macios AVFoundation iOS 26 RC](https://github.com/dotnet/macios/wiki/AVFoundation-iOS-xcode26.0-rc) |
| Foto alta resolución: 12/24/48 MP; 48 MP es de un solo fotograma; 24 MP fusionado; solo con preset `.photo`; tipos: procesada, horquillado, Bayer RAW, ProRAW. | ✅ | [WWDC26 sesión 304](https://developer.apple.com/videos/play/wwdc2026/304/) |
| **La exposición e ISO manuales solo se respetan con `photoQualityPrioritization = .speed`**; `.balanced` y `.quality` usan fusión. | ✅ (WWDC26 Group Lab, transcripción literal) | [WWDC26 8018](https://developer.apple.com/videos/play/wwdc2026/8018/) |
| Los fotogramas ProRes RAW llevan metadatos no compatibles con `CIRAWFilter`; existe un SDK de ProRes RAW para aplicar la corrección de distorsión. | ✅ parcial | WWDC26 8018 / diff SDK |
| ProRAW admite compresión **JPEG XL** (`AVVideoCodecType.jpegXL`, iPhone 16 Pro+). | ✅ | [Apple docs `jpegXL`](https://developer.apple.com/documentation/avfoundation/avvideocodectype/jpegxl), [MacRumors](https://www.macrumors.com/2024/09/09/iphone-16-pro-supports-jpeg-xl-format/) |
| **Apple Reference Image** (iPhone 18 Pro): modo opcional de la Cámara de Apple; «negativo digital seguro» (DNG según InfoQ) revelado vía Private Cloud Compute; firma ML-DSA-87 + RSA-3072; no es C2PA. **Terceros solo pueden verlo** (`PHReferenceImageInfo`), no capturarlo. No disponible para captura en la UE. | ✅ (Apple Support) + 🟡 (InfoQ) | [Apple Support 128064](https://support.apple.com/en-us/128064), [InfoQ](https://www.infoq.com/news/2026/09/apple-reference-image-provenance/) |
| Decodificación AV1 por hardware desde A17 Pro / M3. | ✅ | [Bitmovin](https://bitmovin.com/blog/apple-av1-support/) |
| Codificación AV1 por hardware en iPhone. | ❓ No encontrada. Asumir que **no** existe. | — |
| ProRes interno 4K50 en iOS 27 («Pro Video Storage»); 4K60 y ProRes RAW siguen exigiendo SSD externo. | 🟡 (ProCamera) | ProCamera |
| Grabación a almacenamiento externo (`AVExternalStorageDevice`, iOS 17). | ✅ (conocido, verificar firma en SDK 27) | Docs AVFoundation |
| Camera Control (`AVCaptureControl`, `AVCaptureSlider`, `AVCaptureIndexPicker`, `AVCaptureSystemZoomSlider`, iOS 18) y botones de volumen (`AVCaptureEventInteraction`, iOS 17.2). | ✅ (conocido) | Docs AVFoundation |

### 4.2 Tabla del usuario «Qué permite iOS», corregida

| Función | Soporte real | Nota de implementación |
| --- | --- | --- |
| ISO manual | Sí, `minISO…maxISO` del formato activo. | Nada de rangos universales. |
| Obturación | Sí, `minExposureDuration…maxExposureDuration` del formato. En vídeo ≤ duración de fotograma. | Exposiciones más largas que `maxExposureDuration` → solo por acumulación (rotulado). |
| Apertura física | Solo formatos con `minLensAperture < maxLensAperture` (iPhone 18 Pro principal). | 🟡 API. |
| Enfoque manual | Sí, `lensPosition` 0–1. | Sin metros garantizados; `minimumFocusDistance` en mm sí existe. |
| WB manual | Sí: ganancias RGB, conversión temperatura/tinte ⇄ ganancias, `grayWorldDeviceWhiteBalanceGains` (tarjeta gris). | Respetar `maxWhiteBalanceGain`. |
| Medición evaluativa/central/puntual | **No hay modos de medición en la API.** Solo `exposurePointOfInterest` (y auto). | Central = punto en el centro; puntual = punto + bloqueo; evaluativa = auto del sistema. Alternativa precisa: medición propia de la app en exposición custom (§6.5). |
| Bayer RAW | Sí donde `availableRawPhotoPixelFormatTypes` incluya Bayer. | ❓ Restricciones con dispositivo virtual: comprobar. |
| ProRAW | En Pro compatibles (`isAppleProRAWSupported`). | |
| RAW + HEIF/JPEG | Sí, según combinaciones admitidas por la salida. | |
| Histograma, waveform, vectorscope, false color, peaking, zebra | Implementación propia (Metal). | Sobre señal de monitorización. |
| Shutter angle | Cálculo sobre la duración real. | |
| Focus pull | Animación propia de `lensPosition` con `setFocusModeLocked`. | |
| ProRes RAW | iPhone 17 Pro+. Ver §5.2. | |
| Apple Log 2 | iPhone 17 Pro+ (`supportedColorSpaces` contiene `.appleLog2`). | ✅ |
| Genlock / timecode | iPhone 17 Pro+ con APIs iOS 26. | ✅ parcial |

---

## 5. Las tres decisiones de arquitectura

### 5.1 Detección dinámica de capacidades

Nunca se codifica una lista por modelo de iPhone. Un único servicio consulta AVFoundation y produce una **instantánea inmutable** (`CameraCapabilities`, `Sendable`) que la UI y los controladores consultan.

| Capacidad | Origen en la API |
| --- | --- |
| Cámaras físicas y virtuales, focales | `AVCaptureDevice.DiscoverySession`, `constituentDevices`, `virtualDeviceSwitchOverVideoZoomFactors` |
| Formatos | `device.formats`: dimensiones, `videoSupportedFrameRateRanges`, `supportedColorSpaces`, `isVideoHDRSupported`, `supportedMaxPhotoDimensions`, `minISO/maxISO`, `min/maxExposureDuration`, estabilizaciones, `min/maxLensAperture` (🟡) |
| Foto | `availablePhotoCodecTypes`, `availableRawPhotoPixelFormatTypes`, `isAppleProRAWSupported`, `availablePhotoFileTypes`, `maxPhotoQualityPrioritization` |
| Vídeo | `availableVideoCodecTypes` de la salida, códecs del writer, ProRes/ProRes RAW, Log/Log 2 |
| Enfoque | `isFocusModeSupported`, `isLockingFocusWithCustomLensPositionSupported`, `minimumFocusDistance` |
| WB | `isWhiteBalanceModeSupported`, `isLockingWhiteBalanceWithCustomDeviceGainsSupported`, `maxWhiteBalanceGain` |
| Sincronía | `externalSyncSupported`, timecode |
| Sistema | `ProcessInfo.thermalState`, `device.systemPressureState`, almacenamiento disponible, dispositivo externo |

Reglas:

- **Un control solo aparece si la capacidad existe en el formato activo.** Si no existe, la opción de la hoja se muestra como hoy las no disponibles (sin efecto, VoiceOver «No disponible en esta cámara»). No se esconde la rejilla 3 × 3: el diseño no cambia.
- Cambiar de lente, de modo o de formato recalcula la instantánea y **re-sujeta** (clamp) los valores elegidos.
- La instantánea se puede serializar a JSON para pruebas y diagnóstico (y para que otra instancia razone sobre un dispositivo concreto).

### 5.2 Monitorización separada de captura

```
 Sensor ─┬─► Ruta de MONITORIZACIÓN (preview) ─► LUT de visualización ─► Scopes ─► Rendering (UI .pxd) ─► Pantalla
         │      (puede: LUT, false color, peaking, zebra, magnificación, filtros estéticos de vista)
         │
         ├─► Ruta de CAPTURA FOTO ─► AVCapturePhotoOutput ─► DNG / ProRAW / HEIF / JPEG ─► Original intacto
         │
         └─► Ruta de CAPTURA CINE ─► Salida de película (codificador del sistema) ─► .mov ProRes / HEVC / ProRes RAW
```

- Nada de la ruta de monitorización entra en un original: ni LUT, ni filtros, ni scopes, ni magnificación.
- El vídeo se graba desde la ruta de cine (salida de película o writer alimentado con los buffers nativos del formato — 10 bit 4:2:0/4:2:2 YUV, no BGRA 8 bit).
- El recorte de proporción en vídeo pasa a ser **metadato o recorte en codificación sin reescalar color**; ❓ decidir si el máster de cine se graba a sensor completo y la proporción queda como guía (lo habitual en cine) — Q6.
- Los filtros estéticos (`CameraFilter`) solo afectan a Processed (HEIF/JPEG) y a la vista. Nunca a RAW, ProRAW, Log ni ProRes RAW.

### 5.3 RAW de foto separado de RAW de cine

| | RAW de foto (DNG) | RAW de cine (ProRes RAW) |
| --- | --- | --- |
| Salida | `AVCapturePhotoOutput` | Salida de película / writer con códec `appleProResRAW(HQ)` |
| Unidad | Fotograma único, disparo | Flujo continuo, timecode |
| Tiempo real | No (procesado diferido permitido) | Sí, sin perder fotogramas |
| Almacenamiento | MB por archivo | GB por minuto; normalmente SSD externo |
| Metadatos | EXIF/DNG/XMP/IPTC | QuickTime, timecode, cámara por fotograma |
| Revelado | `CIRAWFilter`, Lightroom, LibRaw | Final Cut / SDK ProRes RAW; **no** `CIRAWFilter` |
| Módulo | `PhotoCapture` | `CinemaCapture` |

No comparten lógica interna de captura; comparten solo `CameraSession`, `Capabilities`, `ExposureEngine`, `FocusEngine` y `Metadata`.

---

## 6. Exposición

### 6.1 Obturación

- Escala en pasos (1/8000 … 30″) recortada a `min/maxExposureDuration` del formato; tercios de paso como ajuste fino opcional.
- **Bloqueo de obturación** (ya existe el candado en el panel).
- **Bulb**: solo si se implementa la captura computacional por acumulación de fotogramas (§10.2); rótulo «Bulb (acumulación)». En vídeo no existe. Si no hay acumulación, Bulb desaparece del panel.
- **Antiparpadeo 50/60 Hz.** La luz parpadea a 2 × red (100 o 120 Hz). Tiempos seguros: múltiplos de 1/100 s (50 Hz) o 1/120 s (60 Hz). En ángulo: θ_seguro = 360° · fps · k / (2 · f_red), k entero ≥ 1. Ejemplos: 24 fps @ 50 Hz → 172,8° (1/50); 25 fps @ 50 Hz → 180°; 24 fps @ 60 Hz → 144° (1/60); 30 fps @ 60 Hz → 180°. Opción: red 50/60 Hz en la configuración; la escala marca los valores seguros.
- **Shutter angle** (vídeo): t = θ / (360° · fps). 180° a 24 fps = 1/48 s. Cambiar entre velocidad y ángulo **no altera** la exposición real; si la combinación no es exacta, se muestra el valor redondeado y la duración real en el detalle. 360° = máximo desenfoque (t = 1/fps). Ya existe el conmutador velocidad/ángulo en el panel.
- **Bloqueo de frame duration** en cine (`videoFrameDurationLocked`, iOS 26) para fps exactos.

### 6.2 ISO

- Manual, Auto, **Auto ISO con límites inferior y superior** configurables (persistidos por perfil).
- Prioridad a obturación con Auto ISO; prioridad a apertura con Auto ISO (solo si hay diafragma).
- Indicador de ganancia (ISO actual en Auto) y advertencias: «ISO al máximo, subexpone», «ISO al mínimo, sobreexpone».
- «Valores nativos y rangos efectivos»: AVFoundation da `minISO/maxISO` por formato; el ISO nativo del sensor no se publica → ❓ no se muestra salvo que se mida.
- Implementación de Auto ISO con límites: en modo custom, un bucle propio fija la duración elegida y ajusta ISO dentro de [límite inferior, superior] según la medición propia (§6.5). Para el AE del sistema, `activeMaxExposureDuration` limita el tiempo pero no el ISO.

### 6.3 Apertura

- **Física**: solo si `minLensAperture < maxLensAperture` (🟡 API iOS 27). Valores: `recommendedLensApertureStops` filtrados por `supportsExposureModeCustom`. En iPhone 18 Pro: f/1.48, 1.8, 2.8, 4. Lectura real con `lensAperture`.
- En lentes fijas: el panel muestra la apertura fija (`lensAperture`) y el control queda inactivo («Apertura fija en esta lente»). No hay escala ficticia.
- **El desenfoque de profundidad (bokeh computacional) es otra función** separada: si se quiere, va como efecto de Processed o depth data, con otro nombre. No vive en el panel Apertura. Esto sustituye a `ParameterCatalog.apertures` (D6).

### 6.4 Modos P/A/S/M (sin pantalla nueva)

El modo es la consecuencia de qué parámetros están en Auto; se muestra como texto en el título o lectura, sin botonera nueva (salvo que el diseño diga otra cosa, Q3).

| Modo | Obturación | Apertura | ISO | Implementación |
| --- | --- | --- | --- | --- |
| P | Auto | Auto | Auto (con límites) | AE del sistema (`continuousAutoExposure`), EV con `exposureTargetBias`. |
| A | Auto | Fija | Auto | `setExposureModeCustom(lensAperture:duration: auto, iso: auto)` (🟡). Solo con diafragma físico. |
| S | Fija | Auto | Auto (límites) | Custom con duración fija + bucle propio de ISO. |
| M | Fija | Fija | Fija o Auto ISO | Custom completo; con Auto ISO, bucle propio. EV actúa como sesgo del bucle. |

- Con exposición manual en foto, forzar `photoQualityPrioritization = .speed` (✅ WWDC26): si no, la fusión ignora los valores.
- Bloqueo AE (`.locked`) y compensación EV ±3 (de `minExposureTargetBias…max`).

### 6.5 Medición

- La API no ofrece modos. Freyja implementa: **Evaluativa** = AE del sistema; **Central** = punto de interés en el centro; **Puntual** = punto de interés del toque.
- En modos custom (S, M con Auto ISO), medición propia sobre la luminancia de la ruta de monitorización (media ponderada central o ventana puntual), con histéresis para no oscilar. Advertencia en la documentación: mide la señal procesada, no el RAW.

---

## 7. Enfoque

| Control | Implementación |
| --- | --- |
| AF-S | `focusMode = .autoFocus` en el punto tocado. |
| AF-C | `.continuousAutoFocus`. |
| MF | `setFocusModeLocked(lensPosition:)`. |
| AF Lock | `.locked` en la posición actual. |
| Focus Tracking | Detección de sujetos (Vision) + punto de interés; en vídeo, la API Cinematic Video (iOS 26) cuando exista. Limitación: el punto de interés no es «seguimiento» nativo en foto. |
| Focus Peaking | Shader Metal sobre la monitorización: gradiente (Sobel/Laplaciano) sobre luminancia, umbral = sensibilidad, color rojo/verde/azul/blanco, intensidad. |
| Focus Magnification | 2×, 4×, 8× de la **imagen de monitorización** en la zona elegida; nunca toca `videoZoomFactor`. |
| Focus Pull | Ver 7.3. |
| Escala de enfoque | Ver 7.4. |

### 7.1 Ubicación en el diseño
Panel «Enfoque» (antes «Profundidad»; renombrado, A4): cápsulas AF-S / AF-C / MF (ya existen `autofocusSingle`, `autofocusContinuous`), candado = AF Lock, escala = posición. Peaking y magnificación: en los paneles contextuales (§2.5); la pantalla de enfoque la diseña Claude.

### 7.2 Restricciones
- `lensPosition` cambia de significado entre lentes: guardar puntos de enfoque por lente.
- En dispositivos virtuales, la lente activa puede cambiar sola con el zoom: al entrar en MF o Focus Pull, fijar la lente (bloqueo de lente, §8.3 cine).

### 7.3 Focus Pull
- Dos o más puntos (posición + nombre), duración por tramo, curva (lineal, ease-in/out, `MotionCurve` existentes), pausas, encadenamiento.
- Motor: temporizador a la frecuencia de fotograma que llama a `setFocusModeLocked`; la cámara tiene latencia de motor, así que la curva es objetivo, no garantía. Grabar en el sidecar la posición real (`lensPosition` observada).

### 7.4 Escala de enfoque
- Siempre se muestra la **posición normalizada**. Los metros solo como estimación, rotulada «≈», si hay calibración: (a) tabla medida por modelo/lente por el usuario (calibración con objetivo a distancias conocidas) o (b) `minimumFocusDistance` como extremo cercano. ❓ No hay escala métrica oficial.

---

## 8. Balance de blancos y color

### 8.1 Balance de blancos (independiente de los filtros estéticos)

- Kelvin + tinte; Auto; bloqueo de Auto; tarjeta gris (`grayWorldDeviceWhiteBalanceGains` en una región); memorias (3–5 ranuras por perfil).
- Presets de interfaz (referencias, no límites):

| Preset | K |
| --- | --- |
| Candlelight | 1800 |
| Tungsten | 3200 |
| Fluorescent | 4000 |
| Flash | 5500 |
| Daylight | 5600 |
| Cloudy | 6500 |
| Shade | 7500 |

Nota: iOS 26 trae valores predefinidos propios (`Tungsten`, `Fluorescent`, `Daylight`, `Cloudy`, `Shadow`); se usan donde coincidan para obtener exactamente las ganancias de Apple.

- Ganancias resultantes recortadas a [1, `maxWhiteBalanceGain`]; si un Kelvin pedido no es alcanzable, se indica.
- **WB de monitorización vs. de archivo**: en RAW/Log, el WB del archivo es metadato (As Shot Neutral en DNG; metadatos en ProRes RAW); la vista puede usar otro WB sin tocar el archivo.
- Ubicación: paneles Balance de blancos y Tinte (existentes).

### 8.2 Perfiles de color de captura y monitorización

| Perfil | Tipo | Disponibilidad |
| --- | --- | --- |
| Rec. 709 (SDR) | Captura | Todos |
| HLG / HDR (Dolby Vision perfil 8.4) | Captura | Formatos con `.HLG_BT2020` |
| Apple Log | Captura | iPhone 15 Pro+ (`.appleLog`) |
| Apple Log 2 | Captura | iPhone 17 Pro+ (`.appleLog2`) ✅ |
| ACES | **Solo visualización / exportación** | Mediante transformaciones (Apple Log → ACES AP0/ACEScct) con LUT o OpenColorIO (BSD-3). |

- **Una LUT de monitorización nunca modifica el archivo.** Formato `.cube` (1D/3D), aplicada en la ruta de monitorización con `CIColorCube`/Metal.
- LUTs de Apple para Log/Log 2 (publicadas por Apple) incluibles si la licencia lo permite ❓.

### 8.3 Herramientas cinematográficas de control

Shutter angle, frame rate (incl. off-speed: grabar a 60/120 y marcar la pista para reproducir a 24/25 — metadato de velocidad de reproducción), focus pull, ISO y WB manuales, apertura física, bloqueo de exposición, de WB y **de lente** (desactivar el cambio automático de la cámara virtual), estabilización según `supportedVideoStabilizationModes` (incl. `lowLatency`, cinemática), audio (fuente, ganancia ❓ limitada en iOS, medidores, formato), timecode y genlock en iPhone 17 Pro+.

---

## 9. Formatos y códecs: clasificación completa

**Categorías.** N = nativo en iOS (fácil). S = viable por software con librería abierta. P = propietario/recreable por ingeniería inversa o especificación pública (riesgo legal). D = descartado.

**Licencias y App Store.** BSD/MIT/Apache/zlib: sin problema. **LGPL**: compatible en teoría con enlace dinámico y posibilidad de re-enlazar; en iOS es delicado (frameworks dinámicos embebidos; hay que entregar objetos para re-enlazar). Evitar salvo necesidad. **GPL**: incompatible en la práctica con los términos de la App Store (precedente VLC 2011). Prohibido.

### 9.1 Imagen

| Formato | Cat. | Implementación | Licencia | Decisión |
| --- | --- | --- | --- | --- |
| DNG (Bayer RAW) | N | `AVCapturePhotoOutput` RAW Bayer → `fileDataRepresentation()` | — | **P0.** Es el «Sensor RAW». |
| DNG (Apple ProRAW) | N | `isAppleProRAWEnabled`; compresión JPEG XL opcional (`.jpegXL`, iPhone 16 Pro+) | — | **P0.** «Computational RAW». |
| Bayer RAW (sin contenedor) | — | Es el contenido del DNG, no un formato aparte. | — | **D** como opción separada. |
| HEIF/HEIC (8 y 10 bit) | N | Salida de foto HEVC; `CIContext.heif10Representation` para derivados | — | **P0.** |
| JPEG | N | Salida de foto / ImageIO | — | **P0.** |
| TIFF 8/16/32 bit | N (8/16) / S (32 float) | ImageIO escribe TIFF; 32 bit float ❓ verificar en ImageIO, si no libtiff | libtiff (BSD-like) | **P2**, exportación de revelado. |
| BigTIFF | S | libtiff | BSD-like | **P3**, solo para apilados/panorámicas > 4 GB. |
| PNG (16 bit) | N | ImageIO | — | **P3**, exportación. |
| APNG | N | ImageIO (propiedades de animación PNG) | — | **P3**, solo para ráfagas/time-lapse cortos exportados. |
| JPEG XL | N (decodificación, ProRAW) / S (exportación general) | ImageIO para leer; ❓ escritura general por ImageIO no confirmada → libjxl | libjxl BSD-3 | **P2**, exportación de alta fidelidad/HDR. |
| AVIF | N (lectura) / S (escritura) | ❓ escritura por ImageIO no confirmada → libavif + codificador (libaom BSD-2 / SVT-AV1 BSD-3-Clear) | BSD + licencia de patentes AOM | **P3**, exportación web/HDR. |
| WebP | N (lectura) / S (escritura) | libwebp | BSD-3 | **P3**, exportación web. |
| OpenEXR (half/float) | N/S | ImageIO escribe EXR ❓ verificar; alternativa OpenEXR | BSD-3 | **P2**, apilados HDR, exposición larga, VFX. |
| JPEG 2000 | N (inestable) | ImageIO; informes de fallos en iOS 18 | OpenJPEG BSD-2 | **D**: JPEG XL lo supera y el soporte del sistema es irregular. |
| JPEG XT | — | Sin ecosistema | — | **D**: nadie lo lee. |
| Radiance HDR (.hdr) | S trivial | — | — | **D**: OpenEXR cubre el caso con más precisión. |
| PFM | S trivial | — | — | **D**: OpenEXR/TIFF float lo cubren. |
| QOI | S trivial | — | — | **D**: no aporta a una cámara (ni calidad ni compatibilidad). |
| BMP | N | — | — | **D**: sin compresión ni metadatos útiles. |
| Netpbm (PBM/PGM/PPM) | S trivial | — | — | **D**: formato de laboratorio sin metadatos. |
| FITS | S | cfitsio (licencia tipo BSD) | — | **D** por ahora; reconsiderar solo si se crea un modo astro con apilado. |
| OpenRAW | — | No es un formato, es una iniciativa | — | **D**: no existe nada que implementar. |

### 9.2 Contenedores

| Contenedor | Cat. | Implementación | Decisión |
| --- | --- | --- | --- |
| ISO BMFF | — | Es la base de MP4/MOV/HEIF/AVIF, no una opción de usuario. | **D** como opción; se usa implícitamente. |
| MOV / QuickTime | N | Salida de película / `AVAssetWriter` | **P0** cine (ProRes, ProRes RAW, HEVC Log). |
| MP4 | N | `AVAssetWriter` | **P1** (HEVC/H.264 para entrega). |
| M4A | N | `AVAssetWriter` / `AVAudioFile` | **P3** (solo grabación de audio independiente). |
| WAV / RF64 (BWF) | N (WAV) / S (RF64 trivial) | `AVAudioFile`; RF64 escribiendo la cabecera ds64 a mano para > 4 GB | **P2** audio dual-system con timecode BWF. |
| Matroska (MKV) | S | libwebm (BSD-3) para escribir; o escritor EBML propio | **P3**, solo exportación de archivo (FFV1). |
| WebM | S | libwebm | **P3**, exportación web (VP9/AV1 + Opus). |
| MXF (OP1a) | S/P | bmx/libMXF (BBC, BSD-3); norma SMPTE ST 377 | **P4 investigación**: útil para broadcast (DNxHR/XDCAM), pero coste alto. |
| MPEG-TS | S | — | **D**: transporte para emisión; HLS usa fMP4. No aporta a grabación. |

### 9.3 Códecs de vídeo

| Códec | Cat. | Captura en tiempo real | Exportación | Decisión |
| --- | --- | --- | --- | --- |
| H.264 / AVC | N (hardware) | Sí | Sí | **P1** compatibilidad, proxies. |
| H.265 / HEVC 8/10 bit, HLG, Log | N (hardware) | Sí | Sí | **P0** cine eficiente y Log/Log 2. |
| ProRes 422 Proxy/LT/422/HQ, 4444 | N en iPhone Pro (codificador del sistema) | Sí, con límites de resolución/fps/almacenamiento | Sí | **P0** cine. No hace falta ingeniería inversa: Apple lo ofrece. |
| ProRes RAW / RAW HQ | N en iPhone 17 Pro+ | Sí, normalmente a SSD | — | **P1** (detrás de detección de capacidades). |
| Motion JPEG | N (`AVVideoCodecType.jpeg`) | Sí | Sí | **D**: ProRes Proxy/H.264 intra son mejores intermedios. |
| AV1 | N (decodificar) / S (codificar) | ❓ No hay codificador hardware conocido en iPhone → no | Offline con SVT-AV1 (BSD-3-Clear + patentes AOM) | **P4** exportación offline. |
| VP9 | S | No | libvpx (BSD-3), offline | **P4** solo si se exporta WebM. |
| FFV1 | S | No (coste CPU) | Offline. Especificación abierta **RFC 9043** → implementación limpia propia o FFmpeg (LGPL, evitar) | **P3** exportación de archivo/preservación (documental). |
| DNxHD / DNxHR | P | No | Norma SMPTE ST 2019-1 (VC-3) pública; codificador de FFmpeg (LGPL); posibles patentes/licencia de Avid | **P4 investigación**: solo transcodificación offline, previa consulta legal. |
| H.266 / VVC | S | No | VVenC (BSD-3-Clear), muy costoso; sin decodificación en el ecosistema Apple | **D**: nadie podría reproducirlo. |

**Nota sobre «recrear ProRes por ingeniería inversa».** Existen codificadores ProRes obtenidos por ingeniería inversa (FFmpeg `prores_ks`/`prores_aw`, LGPL) y Apple publicó la descripción del bitstream en SMPTE RDD 36. En iOS **no tiene sentido**: el sistema ya lo codifica en hardware con licencia de Apple. Igual con ProRes RAW: FFmpeg tiene un decodificador desde 2025 ([lista de FFmpeg](https://ffmpeg.org/pipermail/ffmpeg-devel/2025-July/346456.html)), útil solo como referencia para leer archivos fuera de Apple; la captura es nativa.

**Ingeniería inversa ética (criterio del proyecto).** Solo se usa cuando (1) no hay vía nativa, (2) existe especificación pública o implementación con licencia permisiva, (3) no se eluden protecciones (DRM) ni se copia código propietario, (4) se documenta la fuente. Riesgos residuales: patentes (DNxHR, AV1 reclamaciones de pools) y marcas (no usar «ProRes» o «DNxHR» en nombres de producto sin licencia).

### 9.4 Códecs de audio

| Códec | Cat. | Decisión |
| --- | --- | --- |
| PCM / LPCM 24 bit | N | **P0** cine (en MOV y WAV). |
| AAC | N | **P1** entrega MP4. |
| ALAC | N | **P3** audio sin pérdida en M4A/MOV. |
| FLAC | N (AudioToolbox codifica FLAC ❓ confirmar en iOS 27) / libFLAC BSD-3 | **P3** grabación de audio independiente. |
| Opus | N (AudioToolbox, ❓ confirmar contenedor) / libopus BSD-3 | **P4**, solo para WebM. |
| MP3 | N (solo decodificar) | **D** como captura: AAC es superior; MP3 no aporta. |
| WavPack | S (BSD-3) | **D**: FLAC/ALAC cubren lo sin pérdida con mejor soporte. |

### 9.5 Modelo de «Formato / Contenedor / Opción extra» en el globo (diseño actual)

En **Foto**:

| Fila | Opciones (según capacidades) |
| --- | --- |
| Formato | Sensor RAW (DNG) · ProRAW (DNG) · RAW + HEIF · RAW + JPEG · HEIF · JPEG |
| Contenedor | Derivado: DNG (sin pérdida / JPEG XL en ProRAW) · HEIC · JPG. Solo editable donde haya alternativa real. |
| Opción extra | Contextual (A5): nivel No-Fusion, resolución (12/24/48 MP), compresión… solo las que el formato necesite; varias → deslizador vertical. |
| Compresión | Calidad HEIF/JPEG; desactivada con RAW (ya diseñado). |

En **Vídeo**:

| Fila | Opciones |
| --- | --- |
| Formato | ProRes RAW · ProRes (HQ/422/LT/Proxy) · HEVC · H.264 |
| Contenedor | MOV · MP4 (solo HEVC/H.264) |
| Opción extra | Contextual (A5): perfil Rec.709 · HLG · Apple Log · Apple Log 2, resolución, fps… según el códec. |
| Compresión | Bitrate HEVC/H.264; desactivada con ProRes/ProRes RAW. |

Resolución y fps entran como opciones extra contextuales (A5). Vídeo: por omisión se graba recortado a la proporción elegida; en CINEMA, sensor completo + guía (A3, configurable).

---

## 10. Captura de foto

### 10.1 Niveles No-Fusion (función prioritaria)

| Nivel | Qué es | Configuración |
| --- | --- | --- |
| 1. **Sensor RAW** (prioritario) | Bayer DNG, sin la fusión de ProRAW, procesado mínimo. | Formato RAW Bayer; `photoQualityPrioritization = .speed`; sin Deep Fusion/Smart HDR. ❓ Comprobar resolución Bayer real (12 vs 48 MP) por sensor. |
| 2. **Computational RAW** | Apple ProRAW: DNG lineal con fusión multi-imagen. | `isAppleProRAWEnabled = true`; calidad según usuario; JPEG XL opcional. |
| 3. **Processed Capture** | HEIF o JPEG con el procesado elegido (fusión, estilos). | Salida procesada; filtros estéticos solo aquí. |

Las tres se presentan como opciones independientes y rotuladas. RAW + procesada simultánea donde la salida lo admita.

### 10.2 Captura avanzada

| Función | Implementación | Prioridad |
| --- | --- | --- |
| Ráfaga configurable | Disparos sucesivos con ajustes preparados (`setPreparedPhotoSettingsArray`), captura responsiva. | P1 |
| Temporizador | 2/5/10 s; háptico suave en cada segundo ❓ (valorar sobriedad). | P1 |
| Intervalómetro | Intervalo, número, duración; bloqueo de pantalla, gestión térmica. | P2 |
| Horquillado de exposición | `AVCapturePhotoBracketSettings` con `AVCaptureAutoExposureBracketedStillImageSettings`. | P2 |
| Horquillado manual ISO/obturación | `AVCaptureManualExposureBracketedStillImageSettings`. | P2 |
| Focus bracketing | Secuencia de `lensPosition` + disparo; apilado fuera de la app o P4 dentro. | P3 |
| Resolución nativa | `maxPhotoDimensions` según `supportedMaxPhotoDimensions` (12/24/48 MP). | P1 |
| Exposición larga / Bulb simulado | Acumulación de fotogramas (promedio/max) en float → EXR/TIFF 32 o DNG lineal; rotulado «computacional». | P3 |
| Panorámica manual | Exposición y WB bloqueados, guía de solape, unión (Vision para registro). | P4 |
| Flash y luz auxiliar | Ya existe (flash/linterna). | — |

---

## 11. Metadatos, integridad y PRESS

### 11.1 Campos IPTC (prensa)

| Campo | IPTC Core / Ext | Ejemplo de origen |
| --- | --- | --- |
| Creator | `dc:creator` | Perfil |
| Caption | `dc:description` | Usuario (antes o después) |
| Headline | `photoshop:Headline` | Usuario |
| Keywords | `dc:subject` | Usuario / plantillas |
| Date Created | `photoshop:DateCreated` | Reloj (con zona) |
| Location Created | `Iptc4xmpExt:LocationCreated` | GPS opcional |
| Location Shown | `Iptc4xmpExt:LocationShown` | Usuario |
| Event | `Iptc4xmpExt:Event` | Usuario |
| Credit Line | `photoshop:Credit` | Perfil |
| Copyright Notice | `dc:rights` | Perfil |
| Source | `photoshop:Source` | Perfil |

Escritura: ImageIO (`CGImageMetadata`, diccionario IPTC) dentro de HEIF/JPEG/DNG, y sidecar XMP siempre que el original sea RAW. En vídeo, `AVMetadataItem` (QuickTime/XMP).

### 11.2 Integridad documental

- **Original intocable**: se escribe una vez; los cambios (filtros, recortes, metadatos añadidos después) generan derivados o sidecars.
- **SHA-256** del archivo original (CryptoKit) calculado sobre los bytes exactos guardados; guardado en el sidecar y en un **registro de modificaciones** (JSON Lines, cada entrada encadena el hash de la anterior para detectar manipulaciones).
- Conservación EXIF; exportación XMP; geolocalización opcional (ya existe `LocationTagger`, apagada por omisión); fecha/hora con zona; identificación del dispositivo y del módulo óptico (focal, lente física, apertura real, `lensPosition`).
- Destino: además de Fotos, una carpeta de la app accesible en Archivos (Fotos no conserva sidecars ni el registro).
- **Procedencia firmada (opcional, P4)**: manifiestos **C2PA** con c2pa-rs (Apache-2.0/MIT). La firma con certificado propio es posible; la confianza depende de la lista de confianza C2PA. **Apple Reference Image** no es accesible a terceros para capturar; solo para leer (`PHReferenceImageInfo`, 🟡). Freyja puede *detectar y mostrar* si una imagen importada lo lleva.

### 11.3 Perfiles PHOTO / CINEMA / PRESS

| Perfil | Control principal | Secundario |
| --- | --- | --- |
| PHOTO | LENS · APERTURE · SHUTTER · ISO · WB | Enfoque, medición, RAW, histograma, horquillado |
| CINEMA | LENS · FPS · ANGLE · ISO · WB · FOCUS | Códec, resolución, LUT, waveform, false color, audio, almacenamiento |
| PRESS | LENS · SHUTTER · ISO · FOCUS · RAW+JPEG | Metadatos, localización, integridad, ráfaga |

Un perfil es un conjunto persistido: formato, No-Fusion, límites Auto ISO, WB memorias, red 50/60 Hz, LUT, metadatos por omisión, destino. Hay perfiles personalizados y memorias de configuración. **Se elige con el segmentado Photo · Cinema · Press de Menu (v2, nombres provisionales).** Los perfiles guardan ajustes y no sustituyen a la píldora Foto/Vídeo. Red eléctrica: 50 Hz por omisión, configurable (A7). False color: una sola paleta, configurable (A8).

---

## 12. Monitorización (cine)

| Herramienta | Implementación (Metal compute sobre la ruta de monitorización) | Prioridad |
| --- | --- | --- |
| Histograma luminancia y RGB | Reducción por bloques en GPU, 256 bins | P1 |
| Waveform | Columna × nivel, acumulación | P2 |
| Vectorscope | Cb/Cr acumulado con graticula 75 % | P3 |
| False Color | Tabla de IRE → color (por perfil; en Log, sobre la señal Log decodificada) | P2 |
| Zebra | Umbrales configurables (70, 90, 100 % IRE), patrón animado | P2 |
| Clipping | Altas luces y negros recortados por canal | P2 |
| Peaking / Magnificación | §7 | P2 |
| Guías de encuadre | Ya existen cuadrícula y proporciones | — |

**Distinción obligatoria**: los scopes miden la señal de monitorización (procesada o Log). Cuando haya RAW disponible (foto), se puede medir el RAW tras capturar (histograma RAW real en la revisión). La UI indica qué se está midiendo.

**Superficie de diseño: paneles contextuales del v2** (§2.5). Histograma con R, G, B y luminancia en un solo gráfico, barras gruesas.

---

## 13. Grabación externa y operación

| Función | Implementación |
| --- | --- |
| SSD USB-C | `AVExternalStorageDevice` (+ discovery session); URLs de grabación del dispositivo. |
| Selección de destino | Interno / externo / carpeta de app; por perfil. |
| Estimación de espacio y duración | Bitrate esperado por códec/resolución/fps (tabla medida) ÷ espacio libre. |
| Prueba de velocidad de escritura | Escritura secuencial de prueba antes de habilitar ProRes/ProRes RAW de alta tasa. |
| Errores y fotogramas perdidos | Contador de `didDrop` / estado del writer; aviso visible y háptico de advertencia. |
| Térmico | `thermalState` y `systemPressureState`; reducir fps/proxies antes de que el sistema corte. |
| Proxies | Segundo codificador H.264/HEVC a baja resolución desde la ruta de cine ❓ rendimiento; desactivable. |
| Audio | Fuente (integrado/USB), medidores, PCM 24 bit; WAV/RF64 dual-system. |
| Timecode / genlock | iPhone 17 Pro+: `AVCaptureTimecodeGenerator`, `AVExternalSyncDevice`. |

Sin gestión de almacenamiento no se ofrecen ProRes de alta resolución ni ProRes RAW.

---

## 14. Entrada física y bloqueo

- **Camera Control** (iPhone 16+): `AVCaptureSystemZoomSlider`, `AVCaptureSystemExposureBiasSlider`, sliders propios (`AVCaptureSlider`) para ISO/obturación/enfoque, `AVCaptureIndexPicker` para perfiles. Decidido (A6): pulsar dispara, deslizar hace zoom y, con un parámetro en edición, mueve ese control.
- **Volumen y accesorios remotos**: `AVCaptureEventInteraction` (disparo/grabar).
- **Controles circulares que imitan anillos**: la cúpula del zoom ya lo hace; los paneles usan escala lineal. Anillos adicionales → diseño.
- **Valores editables directamente**: tocar el valor grande del panel abre un teclado numérico ❓ (diseño).
- **Bloqueo de controles**: el candado del panel ya existe por parámetro; bloqueo global → diseño.

---

## 15. Arquitectura propuesta (monolito modular)

Mantiene el criterio actual: un único target; cada carpeta de `Freyja/` es un módulo con su entrada en `module-access.json` y sus pruebas en la carpeta homónima.

| Módulo | Responsabilidad | Usa | Frameworks |
| --- | --- | --- | --- |
| `App` | Entrada, inyección. | todos los de nivel superior | SwiftUI |
| `Features/Camera` | Pantalla y modelo de interacción (existente). Traduce gestos a órdenes de los motores. | DesignSystem, Motion, Rendering, CameraKit/* , Monitoring, Profiles, Storage | SwiftUI, UIKit, Observation |
| `Rendering` | Composición de la UI .pxd (existente). Recibe la imagen de monitorización ya procesada y las capas de scopes. | DesignSystem, Monitoring (tipos) | CoreImage, Metal… |
| `CameraKit/Capabilities` | `CameraCapabilities` (instantánea `Sendable`), sondeo, re-sujeción de valores. | — | AVFoundation |
| `CameraKit/Session` | Grafo de sesión, selección de dispositivo físico/virtual, `activeFormat`, bloqueo de lente, colas. | Capabilities | AVFoundation |
| `CameraKit/Exposure` | P/A/S/M, Auto ISO con límites, medición propia, shutter angle, antiparpadeo, EV. Lógica pura + adaptador AVFoundation. | Capabilities, Session | AVFoundation |
| `CameraKit/Focus` | AF-S/AF-C/MF, tracking, focus pull, escala. | Capabilities, Session, Motion | AVFoundation, Vision |
| `CameraKit/WhiteBalance` | Kelvin/tinte ⇄ ganancias, presets, tarjeta gris, memorias. | Capabilities, Session | AVFoundation |
| `PhotoCapture` | Sensor RAW / ProRAW / Processed, RAW+X, ráfaga, horquillado, temporizador, intervalómetro, acumulación. | Session, Exposure, Focus, Metadata, Storage | AVFoundation, ImageIO |
| `CinemaCapture` | Pipeline de película (HEVC/ProRes/ProRes RAW), Log/Log 2, fps, off-speed, audio, timecode, genlock, proxies. | Session, Exposure, Focus, Metadata, Storage | AVFoundation, AudioToolbox |
| `Monitoring` | Ruta de vista: LUT, scopes, peaking, zebra, false color, magnificación. **Nunca** escribe archivos. | Capabilities | Metal, CoreImage |
| `Metadata` | EXIF/IPTC/XMP, sidecars, SHA-256, registro encadenado, (C2PA). | — | ImageIO, CryptoKit, AVFoundation |
| `Storage` | Destinos (Fotos, Archivos, SSD), estimaciones, prueba de escritura, térmico. | — | Photos, AVFoundation |
| `MediaExport` | Derivados por software (JXL, AVIF, WebP, EXR, TIFF/BigTIFF, FFV1/MKV, WebM). Envuelve librerías C con licencia permisiva. | Metadata, Storage | — |
| `Profiles` | PHOTO/CINEMA/PRESS, personalizados, memorias, persistencia. | — | Foundation |
| `DesignSystem`, `Motion` | Existentes. | | |

Reglas de dependencia:

1. `Monitoring` no depende de `PhotoCapture`/`CinemaCapture` ni al revés (separación §5.2 verificable con `check_boundaries.py`).
2. `PhotoCapture` y `CinemaCapture` no se nombran entre sí (separación §5.3).
3. Los motores (`Exposure`, `Focus`, `WhiteBalance`) tienen núcleo puro (`nonisolated`, `Sendable`, testeable sin cámara) y un adaptador delgado a AVFoundation.
4. `Features/Camera` no importa AVFoundation; habla con protocolos (como hoy `MediaCapturing`).
5. Librerías de terceros: solo en `MediaExport`, solo licencias permisivas, listadas en `module-access.json` con motivo y licencia.

Pruebas nuevas: capacidades simuladas desde JSON (varios iPhone), matemáticas de shutter angle/antiparpadeo/WB, bucle Auto ISO, pipeline de metadatos (hash y XMP), y UI-tests de que los controles sin capacidad quedan inactivos.

---

## 16. Plan por fases

| Fase | Objetivo | Entregables | Depende de |
| --- | --- | --- | --- |
| **F0 Saneamiento** | Base limpia. | Corregir D1–D5, D15–D18 en docs; commit; renumerar recorridos; crear `CameraKit/Capabilities` y volcado JSON; elegir dispositivo físico vs. virtual por modo. | — |
| **F1 Foto manual y No-Fusion** | Que los paneles existentes controlen la cámara. | ISO, obturación, EV, WB/tinte, enfoque, apertura física (iPhone 18 Pro); P/A/S/M; Auto ISO con límites; bloqueos; Sensor RAW / ProRAW / Processed; RAW+HEIF/JPEG; resolución 12/24/48; histograma básico; temporizador y ráfaga. Corrige D6–D12, D14. | F0 |
| **F2 Monitorización** | Ruta de vista independiente. | Módulo `Monitoring`; LUT `.cube`; peaking; magnificación; zebra; false color; clipping; waveform. Superficie: paneles contextuales (§2.5). | F0 |
| **F3 Cine** | Pipeline de película correcto. | `CinemaCapture` (D13); formatos/fps/espacio de color; HEVC 10 bit, ProRes, Log/Log 2; shutter angle y antiparpadeo; bloqueo de lente; estabilización; audio PCM; contador de frames perdidos; térmico. | F0, F2 |
| **F4 Almacenamiento pro** | Operación profesional. | SSD externo; estimaciones; prueba de escritura; ProRes RAW; proxies; timecode y genlock. | F3 |
| **F5 Enfoque avanzado** | Herramientas de cine. | Focus pull multipunto; tracking; escala con calibración. | F1, F2 |
| **F6 Captura avanzada** | Fotografía artística. | Horquillados; intervalómetro; focus bracketing; exposición larga por acumulación (Bulb rotulado); panorámica. | F1 |
| **F7 PRESS e integridad** | Documental/prensa. | IPTC/XMP; sidecars; SHA-256; registro encadenado; derivados sin sobrescribir; perfiles PHOTO/CINEMA/PRESS (segmentado de Menu, §2.5); lectura de Reference Image; C2PA opcional. | F1 |
| **F8 Exportación por software y entrada física** | Formatos abiertos y controles físicos. | JXL, EXR, TIFF 32/BigTIFF, AVIF, WebP, PNG/APNG; FFV1/MKV; WebM (VP9/AV1 offline); Camera Control; volumen; MXF/DNxHR solo como investigación. | F1, F3 |

Prioridades globales: P0 = F0–F1; P1 = F2–F3; P2 = F4–F6; P3 = F7; P4 = F8 y todo lo marcado «investigación».

---

## 17. Preguntas abiertas para el autor

La lista de trabajo derivada de estas preguntas, con la guía de diseño explicada paso a paso, está en [`GUIA_TAREAS.md`](GUIA_TAREAS.md).

| # | Pregunta | Recomendación |
| --- | --- | --- |
| Q1 | ~~¿Tipografía condensada o estándar?~~ | **Resuelta:** SF Pro Display de anchura estándar. |
| Q2 | ~~¿Dónde viven los scopes, peaking, magnificación, LUT y resolución/fps?~~ | **Resuelta en parte:** scopes y ayudas en los paneles contextuales (§2.5); resolución/fps como opción extra. LUT, pendiente. |
| Q3 | ~~¿Cómo se eligen los perfiles?~~ | **Resuelta:** segmentado de Menu; guardan ajustes (§2.5). |
| Q4 | ¿Dónde se editan los metadatos IPTC? | Formulario nativo (sheet de sistema), coherente con «opciones en disposición nativa de iOS». |
| Q5 | ~~¿Renombrar «Profundidad» a «Enfoque»?~~ | **Resuelta:** sí (A4). |
| Q6 | ~~¿Sensor completo o recortado?~~ | **Resuelta:** recortado por omisión; CINEMA completo + guía; configurable (A3). |
| Q7 | ~~¿Qué va en «Opción extra»?~~ | **Resuelta:** contextual, puede haber varias (A5). |
| Q8 | ~~¿Qué hace el Camera Control?~~ | **Resuelta:** pulsar dispara, deslizar hace zoom o mueve el control en edición (A6). |
| Q9 | ~~¿App Store?~~ | **Resuelta:** sí; sin GPL, se evita LGPL (A1). |
| Q10 | ~~¿Destino por omisión?~~ | **Resuelta:** Fotos en PHOTO; Fotos + Archivos en PRESS; a elegir en CINEMA (A2). |

---

## 18. Descartes (resumen en una línea cada uno)

- **BMP**: sin compresión ni metadatos útiles.
- **Netpbm (PBM/PGM/PPM)**: formato de laboratorio, sin metadatos.
- **QOI**: no mejora ni calidad ni compatibilidad para una cámara.
- **JPEG XT**: sin ecosistema que lo lea.
- **JPEG 2000**: superado por JPEG XL y con soporte del sistema inestable.
- **Radiance HDR** y **PFM**: OpenEXR cubre el caso con más precisión y metadatos.
- **FITS**: solo tendría sentido en un modo astro (reconsiderable).
- **OpenRAW**: no es un formato.
- **Bayer RAW como opción separada**: es el contenido del DNG.
- **ISO BMFF como opción**: es la base implícita de MOV/MP4/HEIF.
- **MPEG-TS**: transporte de emisión, no grabación.
- **Motion JPEG**: ProRes Proxy y H.264 son mejores intermedios.
- **H.266/VVC**: nadie podría reproducirlo en el ecosistema Apple.
- **MP3 como captura**: AAC es superior y nativo.
- **WavPack**: FLAC/ALAC cubren lo sin pérdida con mejor soporte.
- **Apertura simulada en el panel Apertura**: el desenfoque computacional es otra función.
- **Bulb real**: iOS no lo permite; solo acumulación rotulada.

---

## 19. Referencias

**Apple**
- [Final Cut Camera 2.0 / iPhone 17 Pro — Newsroom](https://www.apple.com/in/newsroom/2025/09/apple-announces-final-cut-camera-2-0/)
- [WWDC26 · Implement high resolution photo capture](https://developer.apple.com/videos/play/wwdc2026/304/)
- [WWDC26 · Camera and Photo Technologies Group Lab](https://developer.apple.com/videos/play/wwdc2026/8018/)
- [AVVideoCodecType.jpegXL](https://developer.apple.com/documentation/avfoundation/avvideocodectype/jpegxl)
- [Apple Reference Image — Soporte](https://support.apple.com/en-us/128064)
- Documentación AVFoundation: `AVCaptureDevice` (exposición, enfoque, WB), `AVCapturePhotoOutput` (RAW/ProRAW), `AVExternalStorageDevice`, `AVCaptureControl`, `AVCaptureEventInteraction`.

**Terceros**
- [iPhone 18 Pro, apertura variable — MacObserver](https://www.macobserver.com/tips/round-ups/iphone-18-pro-variable-aperture-one-lens-shot-list-four-stops/)
- [AppleInsider](https://appleinsider.com/articles/26/09/09/iphone-18-pros-variable-aperture-is-incredible-but-looks-real-fragile)
- [ProCamera v27](https://procamera-app.com/en/blog/one-week-with-the-new-iphone-18-pro-exploring-variable-aperture-with-procamera-v27-0/)
- [API de apertura iOS 27 — theswift.dev](https://www.theswift.dev/posts/add-aperture-priority-controls-for-iphone-18-pro/)
- [Diff AVFoundation iOS 26 — dotnet/macios](https://github.com/dotnet/macios/wiki/AVFoundation-iOS-xcode26.0-rc)
- [InfoQ · Apple Reference Image](https://www.infoq.com/news/2026/09/apple-reference-image-provenance/)
- [Bitmovin · AV1 en Apple](https://bitmovin.com/blog/apple-av1-support/)
- [FFmpeg · decodificador ProRes RAW (2025)](https://ffmpeg.org/pipermail/ffmpeg-devel/2025-July/346456.html)

**Especificaciones y librerías** (licencias según su repositorio; confirmar versión al integrar)
- DNG Specification (Adobe) · SMPTE RDD 36 (ProRes) · SMPTE ST 2019-1 (VC-3/DNxHD) · SMPTE ST 377 (MXF) · IETF RFC 9043 (FFV1) · RFC 8794 (EBML/Matroska) · IPTC Photo Metadata Standard · C2PA 2.x.
- libjxl (BSD-3) · libavif (BSD-2) · libaom (BSD-2 + patentes AOM) · SVT-AV1 (BSD-3-Clear + patentes AOM) · dav1d (BSD-2) · libwebp (BSD-3) · libvpx (BSD-3) · libwebm (BSD-3) · OpenEXR (BSD-3) · libtiff (tipo BSD) · OpenJPEG (BSD-2) · libFLAC (BSD-3) · libopus (BSD-3) · OpenColorIO (BSD-3) · bmx/libMXF (BSD-3) · c2pa-rs (Apache-2.0/MIT) · **evitar**: FFmpeg (LGPL/GPL), LibRaw (LGPL/CDDL), x264/x265 (GPL), LAME (LGPL).
