# Arquitectura y recorridos

Freyja es una app de iOS para iPhone: un monolito modular dentro de un único target de aplicación. Cada carpeta de `Freyja/` es un módulo con una responsabilidad. Las dependencias entre módulos están en [la lista de accesos](Tools/module-access.json) y las comprueba `bash Tools/verify.sh boundaries`.

Este documento describe lo que **existe hoy**. Hacia dónde va el proyecto (capacidades por dispositivo, captura manual, RAW, cine, monitorización, metadatos, formatos y fases) está en el documento maestro [`FREYJA_SPEC.md`](FREYJA_SPEC.md). Cuando un cambio cierre una fase o una decisión de ese documento, actualiza los dos.

## Principios que no se negocian

- **El diseño manda.** La interfaz sigue los .pxd al pie de la letra. Una función nueva se coloca en una superficie que ya existe (hoja de ajustes, paneles de parámetro, globo de ajustes de captura, barra superior); si no cabe, primero se diseña en Pixelmator. Tipografía: la fuente del sistema, SF Pro Display de anchura estándar (decidido; no la condensada).
- **Capacidades, no modelos.** Los rangos (ISO, obturación, apertura, formatos, fps, espacios de color) se leen del dispositivo y del formato activos; no se escriben listas por modelo de iPhone.
- **Monitorización separada de captura.** Lo que se ve (LUT, filtros, ayudas de enfoque y exposición) nunca entra en un original.
- **RAW de foto separado de RAW de cine.** DNG y ProRes RAW no comparten lógica de captura.

## Estado de la captura

La interfaz está más avanzada que la captura. Estas son las diferencias conocidas, con su fase en [`FREYJA_SPEC.md`](FREYJA_SPEC.md):

| Pieza | Hoy | Fase |
| --- | --- | --- |
| Paneles de parámetro (recorrido 12) | Cambian estado y escala; la captura no los lee. | F1 |
| Escalas de ISO, enfoque y balance de blancos | Listas fijas en `ParameterCatalog`. Deben salir del formato activo; el enfoque es una posición de lente normalizada, no metros. | F0–F1 |
| Apertura | Escala de f/1,4 a f/16 pensada como profundidad simulada. Pasa a ser apertura física solo donde exista (iPhone 18 Pro, cámara principal) y fija en el resto; el desenfoque computacional es otra función. | F1 |
| Bulb | Modo del panel de obturación. Solo existirá como exposición por acumulación, rotulada como tal. | F1, F6 |
| Ajustes de captura (recorrido 9) | Formato, contenedor y compresión no afectan a lo que se guarda; «Contenedor» mezcla formato y contenedor. | F1 |
| Vídeo (recorrido 7) | Se graba desde los fotogramas de la vista previa (BGRA 8 bit, con recorte y filtro). Debe grabarse desde una ruta de cine propia. | F3 |
| Foto (recorrido 7) | El filtro y el recorte reescriben el original. Debe quedar intacto y el filtro, ir a un derivado o solo a la captura procesada. | F1 |
| Dispositivo | Cámara virtual con más lentes y preajustes `.photo`/`.high`, sin elegir `activeFormat`. | F0–F1 |

## Mapa de módulos

| Módulo | Responsabilidad | Usa | Pruebas |
| --- | --- | --- | --- |
| [`App`](Freyja/App) | Punto de entrada; elige el fondo según el argumento de lanzamiento. | Features/Camera, Capture | [UI](FreyjaUITests) |
| [`Features/Camera`](Freyja/Features/Camera) | Pantalla, zonas táctiles, gestos y estado de interacción. | DesignSystem, Motion, Rendering, Capture | [Modelo](FreyjaTests/Features/Camera) |
| [`Rendering`](Freyja/Rendering) | Composición en Core Image y kernels Metal; vista con capa Metal y hilo de render propio. | DesignSystem, Capture | [Fidelidad](FreyjaTests/Rendering) |
| [`Capture`](Freyja/Capture) | Fondo (cámara trasera), fotos, vídeo con audio, zoom, guardado en Fotos y el último elemento de Fotos para la galería. | DesignSystem | [Captura](FreyjaTests/Features/Camera/CaptureTests.swift) (con una captura simulada) y UI |
| [`DesignSystem`](Freyja/DesignSystem) | Tokens generados desde el .pxd, tokens de interacción, catálogo de controles, geometría del selector, rejilla de diseño de los paneles. | Motion | [Tokens](FreyjaTests/DesignSystem) |
| [`Motion`](Freyja/Motion) | Curvas temporales y valores animados por instante. | — | [Curvas](FreyjaTests/Motion) |

Fuera del target:

- [`Tools/design-import`](Tools/design-import) lee el .pxd, genera los tokens y calibra.
- [`Design/`](Design/README.md) guarda la fuente y los informes.

## Recorrido 1: un fotograma

1. **Fondo.** [`CameraFeedSource`](Freyja/Capture/CameraFeedSource.swift) recibe el fotograma de AVFoundation en su cola y lo guarda. En retrato rota en origen. Coloca la imagen en píxeles del lienzo, cubriéndolo y sin recortar lo que sobresale: el cristal esmerilado desenfoca la imagen entera, como Pixelmator. Sin cámara (simulador, sin permiso o `-FreyjaBackground none`) no hay fuente y el render compone sobre negro. La foto del documento solo existe en las pruebas ([`DocumentContent`](FreyjaTests/Support/DocumentContent.swift)), que la colocan como Pixelmator.
2. **Bucle.** [`MetalCompositeView`](Freyja/Rendering/MetalCompositeView.swift) dibuja a 60 fps en dos hilos. En el principal, un `CADisplayLink` pide a la pantalla el `CameraSceneState` de cada refresco y lo deja, inmutable, tras un cerrojo. En el hilo de render, un `CAMetalDisplayLink` entrega el drawable; con él se calcula la escala (`DesignSpace`: píxeles por punto de diseño), se compone el último estado publicado y se presenta. Lo que hay que hornear (la escena, los símbolos y textos de la app) se encarga a una cola aparte: mientras tanto el fotograma sale sin ese elemento, o con el que había antes en su sitio. Las pruebas hornean en el momento (`bakeQueue = nil`).
3. **Composición.** [`CameraCompositeRenderer.compose`](Freyja/Rendering/CameraCompositeRenderer.swift) aplica las capas del documento de abajo arriba:
   1. Cristal esmerilado: negro opaco, negro al 60/60/89,7 % y copia desenfocada recortada por ese alfa.
   2. Luz de la cúpula: desenfoque, exposición y foco.
   3. Velos degradados.
   4. Obturador: pila normal, efectos recortados al aro y velo de luminosidad.
   5. Cristal en *overlay* + *screen* de píldora, botones y galería. Dentro de la galería va el último elemento de Fotos ([`PhotoLibraryThumbnailSource`](Freyja/Capture/PhotoLibraryThumbnailSource.swift)), recortado al centro y horneado una vez por elemento y tamaño (`PreparedScene.galleryThumbnail(from:)`).
   6. Iconos con su halo.
   7. Light leak.
   8. Marcas y textos del selector.
   9. Hoja de ajustes, si está visible (recorrido 6).
4. **Lo fijo y lo que cambia.** Todo lo que no depende del fondo se hornea una vez por tamaño en [`PreparedScene`](Freyja/Rendering/PreparedScene.swift): coberturas de las formas, capas con efectos, iconos y marcas. En cada fotograma solo se recalculan los desenfoques del fondo y las operaciones por píxel, que Core Image fusiona.
5. **Fórmulas.** Están en [`CompositeKernels.metal`](Freyja/Rendering/CompositeKernels.metal). Su espejo en Python es [`reference.py`](Tools/design-import/calibration/reference.py).

Pruebas: [`MainScreenFidelityTests`](FreyjaTests/Rendering/MainScreenFidelityTests.swift) renderiza el estado del documento sobre la foto y lo compara con el render de Pixelmator, región por región.

## Recorrido 2: una pulsación

1. [`CameraControlsOverlay`](Freyja/Features/Camera/CameraControlsOverlay.swift) coloca una zona táctil por cada [`CameraControl`](Freyja/DesignSystem/CameraControl.swift), de al menos 44 pt. Su `ButtonStyle` informa de `isPressed`.
2. [`CameraInteractionModel.setPressed`](Freyja/Features/Camera/CameraInteractionModel.swift) anima el valor de ese control con `pressIn` o `pressOut`, que rebota un poco.
3. En cada fotograma, el renderer aplica a las capas horneadas del control su `PressFeedbackToken`:
   - **Botones de cristal y galería:** se escalan alrededor de su centro.
   - **Obturador:** se oscurece dentro de su aro, sin cambiar de tamaño.
   - **Iconos de la barra superior:** se oscurecen, sin cambiar de tamaño ni de opacidad.
4. **Barra superior.** Al soltar un icono de la barra superior, `topBarButtonReleased` pasa a su siguiente opción (recorrido 10). El renderer funde el icono blanco con una variante horneada en `activeIconColor` (amarillo) o `warningIconColor` (rojo, linterna), con el halo del documento recoloreado y la misma opacidad y desenfoque.

Los valores están en `CameraMotionTokens`. `reference.py` no modela pulsaciones ni interruptores. En el estado del documento son la identidad, así que la pareja Swift–Python no cambia.

Pruebas: `ControlPressTests`, `TopIconTests.topIconsTurnYellowAwayFromTheirDefaultAndBack` y `CameraControlsUITests.testTopIconsToggle`.

## Recorrido 3: selector Foto/Vídeo y zoom

1. **Selector.** La píldora de cristal ya no es un botón: el render la sigue dibujando y encima va un `Picker` segmentado (Foto/Vídeo), con el mismo margen en los cuatro lados: la vista mide su propia altura y se estrecha en dos veces el hueco vertical que queda en la píldora. Mientras se graba está desactivado.
2. **Zoom.** El zoom se cuenta en factores del gran angular (1× = 24 mm). Se pellizca en cualquier parte de la imagen (`MagnifyGesture`) o se arrastra a los lados sobre la cúpula. El pellizco multiplica el zoom de partida por la escala del gesto. El arrastre convierte los puntos en grados con el radio de la pista (`LensDialGeometry.dragRadius`) y gira la escala. El modelo limita el zoom a la [`LensLayout`](Freyja/DesignSystem/ZoomDialGeometry.swift) del teléfono, suena `lensStopHaptic` al pasar por una lente y, al soltar a menos de `zoomDialSnapDegrees`, se asienta en ella.
3. **Lentes.** La cámara usa el dispositivo virtual con más lentes (triple > doble gran angular > doble > gran angular), que cambia de lente solo al hacer zoom. Si tiene ultra gran angular, su 1 es el ultra gran angular: el primer cambio de lente marca el 1× y la cámara traduce el zoom de la escala al del dispositivo. Al configurarse informa de sus lentes al modelo (`setLensLayout`): ultra gran angular 0,5× (13 mm), gran angular 1× (24 mm), recorte del sensor 2× (48 mm) y teleobjetivo, si hay (3× = 77 mm, 4× = 100 mm, 5× = 120 mm). Sin cámara se usa `LensLayout.fallback`.
4. **Escala del zoom.** La cúpula del selector del documento lleva ahora la escala del zoom (`CameraSceneState.zoomDial`): solo cambia la disposición, el estilo es el del documento. Un puntero amarillo queda fijo encima del centro y la escala gira debajo, `zoomDialDegreesPerDoubling` grados por cada duplicación, con los zooms menores a la izquierda. Hay marcas largas en cada lente (la marca del documento) y cortas a pasos regulares (más cortas y tenues). El factor y la focal de cada lente van a lo largo del radio con la receta de los textos del selector, y la lectura actual («2× 48 mm») va en amarillo bajo el puntero. Los textos de las lentes se apartan del centro. La escala sube desde la barra al empezar el gesto y baja `dialIdleDelay` después de soltar; con «Reducir movimiento» aparece y desaparece por fundido. Para VoiceOver es un control ajustable (`camera.zoomDial`) que salta de lente en lente. Con `zoomDial == nil` (el estado del documento) se dibujan las marcas del .pxd, así que las pruebas de fidelidad no cambian. La geometría de la pista ([`LensDialGeometry`](Freyja/DesignSystem/LensDialGeometry.swift)) es la misma para las dos.

Pruebas: `CaptureTests` (pellizco, arrastre, imán, VoiceOver, aparición), `ZoomDialGeometryTests`, `AppStateRenderTests.theZoomDialDrawsAYellowPointerAndReadout`, `LensDialGeometryTests`, `MainScreenFidelityTests` y `CaptureSettingsUITests.testCaptureModePickerHasEqualInsets`.

## Recorrido 4: del .pxd a los tokens

1. [`pxd.py`](Tools/design-import/freyja_design/pxd.py) abre el zip y lee `metadata.info` (SQLite). Decodifica:
   - los valores `4-tP`;
   - los trazados `CGPath`;
   - los filtros `CIFilter` archivados;
   - los mapas de bits LZ4 encadenados de Apple.
2. [`recipe.py`](Tools/design-import/freyja_design/recipe.py) etiqueta 41 formas por su id de capa y comprueba que el nombre siga siendo el esperado. Después convierte estilos y efectos con las equivalencias de [`calibration.json`](Tools/design-import/freyja_design/data/calibration.json) y calcula la pista del selector.
3. [`emit.py`](Tools/design-import/freyja_design/emit.py) escribe:
   - el Swift de `DesignSystem/Generated`;
   - el JSON de `Design/`;
   - los valores de referencia de las pruebas, calculados con las funciones de `reference.py`.
4. `generate.py --check` (`bash Tools/verify.sh tokens`) falla si algo generado no coincide con el .pxd.

## Recorrido 5: calibración y fidelidad

[`calibrate.py`](Tools/design-import/calibration/calibrate.py) renderiza con `reference.py` solo las etapas implicadas, mide el RMS en la región de cada elemento contra el render de Pixelmator y, con `--write`, guarda el mejor valor.

- `shadows` · `frosted` · `gradient` · `dome` (desenfoque y foco por mínimos cuadrados) · `glass` · `pill` (factor de tilt-shift, medido en píldora, botones y obturador) · `shutter` · `leak`
- `metrics` reescribe [el informe](Design/calibration-report.json) y [la comparativa](Design/calibration-comparison.png).

Los límites de las pruebas de fidelidad son el error del renderer de referencia más margen:

| Región | Límite |
| --- | --- |
| Total, foto y barras | 4/255 |
| Cúpula, obturador y botones de cristal (icono con SF Symbol) | 6/255 |
| Hoja de ajustes completa | 8,5/255 |
| Asa de la hoja | 6/255 |
| Cada opción de la hoja | 15,5/255 |

Los iconos y los textos con SF Symbols o la fuente del sistema no caen en el mismo subpíxel que los trazados de Pixelmator. Por eso sus regiones tienen más margen que en Python, que sigue dibujando los trazados.

`calibrate.py sheet` mide la hoja contra el render de `CámaraMenú.pxd` y, con `--write`, ajusta los campos del panel. La última medición dio 5,02 en la hoja completa, 1,54 en el panel sin controles, 3,56 en el asa y 8,51 en las opciones. En las opciones el error está en los bordes del glifo y del texto.

El margen cubre lo que distingue a Core Image de NumPy: antialias de CoreGraphics frente a Skia, aproximación gaussiana de Core Image, JPEG de la foto y reutilización girada de las marcas. No se aflojan sin una medición y un motivo.

## Recorrido 6: la hoja de ajustes

1. **Apertura.** El botón de ajustes llama a `toggleSettingsSheet()`. La hoja crece desde la píldora Foto/Vídeo (`sheetGrowthAnchor`), desde el ancho de la píldora (`sheetInitialScale`) y con `sheetAppear`; al cerrarse vuelve a ella con `sheetDisappear`. Con «Reducir movimiento» aparece con un fundido, a tamaño completo.
2. **Arrastre.** El asa y el panel siguen al dedo hacia abajo (`presentation`; el crecimiento es `growth`). Hacia arriba, o hacia abajo con la hoja ya desplazada, el arrastre recorre las filas de opciones (punto 3); pasada la última fila solo cede un 12 % con efecto goma. Al cruzar el 30 % del recorrido hay un tic de selección, para avisar de que al soltar se cerrará. Al soltar, la posición proyectada decide entre cerrar (`sheetDisappear`) o volver (`sheetSettle`). Tocar fuera del panel también la cierra.
3. **Opciones.** [`SettingsSheetOption`](Freyja/DesignSystem/SettingsSheetOptions.swift) da a cada hueco de la rejilla de 3 × 3, en orden de lectura, su símbolo y su nombre:

   | Opción | Glifo | Comportamiento |
   | --- | --- | --- |
   | 1. Obturación | `camera.aperture.closed` (reserva: `timer`) | Abre su panel (recorrido 12). |
   | 2. Balance de blancos | `sun.dust.fill` | Abre su panel. |
   | 3. ISO | El texto «ISO», en SF Pro delgada y con tracking amplio | Abre su panel. |
   | 4. Enfoque (antes Profundidad) | `scope` | Abre su panel. |
   | 5. Tinte | `swirl.circle.righthalf.filled` | Abre su panel. |
   | 6. Compensación | `circle.lefthalf.filled.righthalf.striped.horizontal` | Abre su panel. |
   | 7. Apertura | `camera.aperture.open` (reserva: `camera.aperture`) | Abre su panel. |
   | 8. Macro | `camera.macro` encendida, `camera.macro.slash` apagada | Interruptor. |
   | 9. Nivel | `circle.dotted.and.line.horizontal` (reserva: `circle.and.line.horizontal`) | Interruptor. |

   | 10. Zebra | `sun.max.trianglebadge.exclamationmark` | Interruptor. Solo función por ahora: el patrón sobre la imagen está pendiente. |

   **Más de nueve opciones (decisión del autor, 18/12/2026).** La hoja se desplaza en vertical por filas de tres ([`SettingsSheetLayout`](Freyja/DesignSystem/SettingsSheetOptions.swift)). Cada opción a partir de la décima repite la receta de su columna del documento, filas más abajo; el paso entre filas y la ventana visible (las tres filas del documento más medio hueco arriba y abajo) salen de la geometría del .pxd. Las opciones se recortan a esa ventana y, en reposo, la hoja es exactamente la del documento. Al soltar se asienta en una fila entera (`sheetSettle`; con «Reducir movimiento», al instante). Mientras se desplaza, una cápsula fina y blanca en el borde derecho de la hoja indica qué parte se ve (`SettingsSheetLayout.scrollIndicator`, tokens `settingsScrollIndicator…`); aparece y se desvanece con fundidos, tras una pausa en reposo, es decorativa para VoiceOver y no existe con nueve opciones o menos. Las opciones fuera de la ventana no recogen toques, pero VoiceOver las sigue leyendo y la acción de desplazamiento pasa de fila. Encima de la hoja va el segmentado de perfiles Photo · Cinema · Press (diseño v2, Menu): cada perfil guarda y recupera sus parámetros y sus interruptores.

   Los símbolos con reserva todavía no existen en SF Symbols de iOS 27: se pide primero el del diseño y, mientras falte, se dibuja el más parecido. Al pulsar, una opción se encoge (`optionPress`).
4. **Render.** El panel se calcula con el kernel `settingsPanel`: un gris que depende de la luminancia del fondo con dos campos bilineales medidos (más abajo). Los campos siguen a la hoja desplazada y escalada (`SettingsPanelPlacement`); en su sitio es la identidad, que es lo único que modela `reference.py`. Encima van el asa y, por cada opción, el círculo en *overlay*, el glifo y el texto.

5. **Encendido y apagado: siempre blanco y amarillo.** Esta regla vale para todo interruptor de la app, en la hoja y fuera de ella. Apagado es blanco; encendido es amarillo. Los dos colores y el halo (la veladura) son los de los iconos de la barra superior: el glifo de cada opción se hornea con la receta del icono de filtros (`settingsOptionGlyphRecipeIcon`) y, encendido, con la misma variante en `activeIconColor` y el halo recoloreado (`PreparedScene.settingsOptionGlyph`). Un interruptor no se atenúa para indicar que está apagado; solo cambia de color, con `optionHighlight`. Así todos los iconos de la app, arriba y en la hoja, se ven del mismo color y con el mismo halo. La única excepción es la linterna, que se enciende en rojo (recorrido 10).
6. **Render de las opciones.** El modelo pasa a cada opción su glifo, su nombre ya traducido y en mayúsculas, y su amarillo (`SettingsSheetState.optionContents`). El nombre va a la altura de mayúscula del «LIVE» del documento y, si no cabe (`settingsOptionLabelMaxWidth`), reduce su cuerpo. El estado del documento no lleva contenido de la app y dibuja los glifos y el «LIVE» del .pxd, así que la fidelidad no cambia.

Pruebas: `SettingsSheetInteractionTests` (crecimiento desde la píldora, arrastre, umbral, las opciones y su desplazamiento hasta Zebra, interruptores en blanco y amarillo y «Reducir movimiento»), `SettingsSheetLayoutTests`, `SettingsSheetFidelityTests`, `AppStateRenderTests.settingsOptionsDrawTheAppGlyphsAndTurnYellowWhenOn`, `AppStateRenderTests.everySettingsOptionHasAnAvailableSymbol` y `SettingsSheetUITests`.

## Recorrido 7: una foto o un vídeo

1. **Arranque.** [`CameraFeedSource`](Freyja/Capture/CameraFeedSource.swift) pide permiso de cámara y, al contestarse, el de micrófono; después la pantalla pide leer Fotos para la miniatura. Configura una sola sesión con estas salidas: fotogramas (el fondo), foto (`AVCapturePhotoOutput`) y, si hay permiso de micrófono, audio. El preajuste es `.photo` en modo foto y `.high` en modo vídeo.
2. **Foto.** Al soltar el obturador, el modelo llama a `capturePhoto(rotationAngle:)` con el giro que deja la foto derecha según la orientación del teléfono. La foto se guarda en HEIF si se puede.
3. **Vídeo.** El primer toque empieza la grabación y el segundo la termina. `MovieRecorder` escribe con `AVAssetWriter` los mismos fotogramas de la vista previa y el audio, que llegan por la misma cola. Los fotogramas ya vienen en vertical; si el teléfono está en horizontal, el giro va en la matriz de la pista para no rotar cada fotograma. Mientras graba (diseño v2, Recording), el obturador muestra la cara de detener (dibujada dentro del propio botón, para que no tape su centro), el botón izquierdo pausa y reanuda (amarillo en pausa; `MovieRecorder` descarta la pausa y retemporiza las muestras) y el tiempo grabado, sin las pausas, ocupa la píldora. Es una solución provisional: al grabar la vista previa, el vídeo hereda su 8 bit y su filtro (ver «Estado de la captura»).
4. **Fotos.** Las fotos y los vídeos terminados se guardan en la fototeca (`PHPhotoLibrary`) con permiso de solo añadir, pedido en el primer guardado. Si se deniega o Fotos falla, van a la carpeta de Freyja en Archivos (`FilesFallback`, visible por `UIFileSharingEnabled`). La miniatura de la galería muestra la última foto hecha con Freyja; solo si el usuario ya dio acceso de lectura (la app no lo pide) observa la fototeca: cuando cambia el elemento más reciente (foto o vídeo, por fecha de creación), pide una miniatura de 240 × 240 y el renderer la vuelve a hornear.
5. **Sin cámara.** En el simulador o con `-FreyjaBackground none` (pruebas de interfaz), `capture` es `nil`: el obturador y el selector cambian de estado, pero no se guarda nada.

Pruebas: `CaptureTests.shutterTakesAPhotoUprightForTheCurrentOrientation`, `CaptureTests.videoModeStartsAndStopsRecording`, `CaptureTests.theCaptureSettingsButtonPausesTheRecording` y `CaptureUITests.testVideoModeRecordsAndStops`.

## Recorrido 8: la orientación

1. La interfaz está fija en vertical (`UISupportedInterfaceOrientations`). [`CameraScreen`](Freyja/Features/Camera/CameraScreen.swift) escucha la orientación física (`UIDevice`) y la traduce a un giro horario: 0° en vertical, 90° en horizontal girado a la izquierda y −90° girado a la derecha. Boca arriba, boca abajo y del revés conservan la orientación anterior.
2. El documento dibuja los iconos para 90° (`documentIconRotationDegrees`). El modelo anima `iconRotationDegrees` hasta la diferencia con la orientación actual con `iconRotation`; al arrancar en vertical son −90°. Con «Reducir movimiento» los iconos se desvanecen, cambian de orientación y vuelven a aparecer (`iconOrientationFade`).
3. El renderer gira cada icono horneado sobre su centro, redondeado a una esquina de píxel para que un cuarto de vuelta caiga exacto en la rejilla y no emborrone. En el estado del documento el giro es 0, así que la fidelidad no cambia.

Pruebas: `TopIconTests.iconsStartUprightInPortraitAndFollowTheDevice` y `TopIconTests.reduceMotionFadesTheIconsInsteadOfTurning`.

## Recorrido 9: los ajustes de captura

1. **Apertura.** El botón izquierdo de la barra inferior (`cameraModes`, «Ajustes de captura») llama a `toggleCaptureSettings()`. No se abre con la hoja de ajustes visible, y abrir la hoja lo cierra. Tocar fuera del globo o el gesto de escape de VoiceOver lo cierran.
2. **Colocación.** [`CaptureSettingsLayout`](Freyja/DesignSystem/CaptureSettingsTokens.swift) escala el globo de `Ajustes.pxd` (864 × 864 pt de documento) al ancho del lienzo menos `captureSettingsMargin` por lado y pone la punta de la cola a `captureSettingsAnchorGap` por encima del botón. Si la cola no cabe entre el globo y el botón, se encoge en vertical; nunca toca la esquina redondeada.
3. **Dibujo.** [`CaptureSettingsPopover`](Freyja/Features/Camera/CaptureSettingsPopover.swift) es SwiftUI, no pasa por el renderer: halo oscuro desenfocado solo fuera del globo, globo con su degradado radial al 75 %, título, tres filas con `Menu` (formato, contenedor y la opción extra, que solo ofrece algo con los formatos que lo necesitan: `CaptureFileFormat.extraOptions`, hoy la compresión con HEIF y JPEG; con varias, el diseño prevé recorrerlas con un deslizador vertical) y el deslizador de compresión con diez marcas. El globo es translúcido, así que sobre negro se ve gris y sobre la cámara toma su color, como en el documento.
4. **Estado.** [`CaptureSettings`](Freyja/Features/Camera/CaptureSettings.swift) guarda formato (RAW, HEIF, JPEG; HEIF por defecto), contenedor y compresión. Con RAW la compresión no aplica: la sección se atenúa a la opacidad del documento y se desactiva. Por ahora la captura no lee estos valores.
5. **Movimiento y hápticos.** Aparece creciendo desde la punta de la cola (`captureSettingsAppear`) y se va con `captureSettingsDisappear`; con «Reducir movimiento», por fundido. Cambiar un menú da un tic de selección, y el deslizador da otro al pasar por cada marca.

Pruebas: `CaptureSettingsInteractionTests` (apertura, exclusión con la hoja, RAW, hápticos), `CaptureSettingsLayoutTests` (tamaño, cola y marcas) y `CaptureSettingsUITests`.

## Recorrido 10: la barra superior

1. **Opciones.** Cada botón recorre sus opciones en orden y, tras la última, vuelve a la primera ([`TopBarOptions`](Freyja/DesignSystem/TopBarOptions.swift), `CyclingOption`). La primera es la de omisión; en cualquier otra el icono se enciende en amarillo, salvo Live Photo, que no se colorea, y la linterna, que se enciende en rojo. Cada opción tiene su SF Symbol, que el modelo pasa al render en `iconSymbols`.
2. **Símbolos.** Los símbolos de la app se hornean con la receta del icono del documento, al mismo cuerpo que el símbolo del .pxd en esa posición, con sus proporciones, escala mediana y girados como el documento (`ShapeRasterizer.coverage(_:appSymbol:)`). El estado del documento no lleva símbolos y dibuja los del .pxd: la fidelidad no cambia.
3. **Filtros.** Abre el selector del diseño v2 ([`FilterPanel`](Freyja/Features/Camera/FilterPanel.swift), Filters.pxd) en el sitio de la barra inferior, cuyos botones se quitan mientras está abierto: «‹» para cerrar, el nombre del filtro, un carrusel de miniaturas (anterior, elegido y siguiente, apagándose hacia los lados; se arrastra o se toca una de los lados) y «Personalizar», todavía sin función. Los filtros son los fotográficos de Core Image (`CameraFilter`). El filtro se aplica a la vista previa y a lo que se guarda. Con RAW el botón se atenúa y se desactiva y no se filtra nada.
4. **Cuadrícula.** Ninguna, 3 × 3, 5 × 5 y guía áurea (`GridGeometry`), en SwiftUI sobre la toma. Se recuerda entre sesiones (`FreyjaGridMode`).
5. **Proporción.** Once proporciones (`AspectRatioOption`), de la menos a la más alta: 4:3 (la de omisión), 1,37:1, 1,43:1, 16:10, φ, 16:9, 1,85:1, 2,21:1, 2,35:1, 2,59:1 y 4:5, la única más baja que 4:3, al final. Así de una a la siguiente las barras cambian poco y, al subir, la proporción del teléfono se cruza una sola vez. La toma ocupa el ancho y se centra en el hueco del documento ([`CaptureFrameGeometry`](Freyja/DesignSystem/CaptureFrameGeometry.swift)); las barras crecen o encogen a su alrededor y, si la toma no cabe a lo alto, pasan a los lados. Los controles no se mueven. El cambio se anima con suavidad de entrada y salida (`aspectRatioChange`, 0,5 s): las barras solo se deslizan y, si el cambio cruza la proporción del teléfono, primero se retiran las de arriba y abajo y después entran las de los lados (o al revés), sin escalar la toma en diagonal (`CaptureFrameGeometry.transition`). Con «Reducir movimiento» es inmediato. La cámara coloca el fondo para que el recorte de la toma caiga justo dentro, así que lo que se ve es lo que se guarda, y recorta igual fotos y vídeos.
6. **Flash.** Apagado, automático, al disparar (flash en foto, linterna mientras se graba) y linterna siempre encendida.
7. **Live Photo.** Activada por omisión y recordada entre sesiones (`FreyjaLivePhoto`). La foto y su vídeo se guardan juntos en Fotos.
8. **Obturador en vídeo.** En modo vídeo el obturador se funde con el botón de grabar ([`RecordButton`](Freyja/Assets.xcassets/RecordButton.imageset), de `Design/grabar.pxd`), con el borde de su aro sobre el aro del obturador.

Pruebas: `TopBarOptionTests`, `CaptureFrameGeometryTests`, `AppStateRenderTests` y `CameraControlsUITests.testFiltersOpenTheirStripAndApplyAFilter`.

## Recorrido 11: arranque y permisos

1. **Cortina.** Al arrancar el proceso (no al volver de otra app) una cortina negra tapa la pantalla. [`CameraScreen`](Freyja/Features/Camera/CameraScreen.swift) pide el permiso de cámara, el único imprescindible; con él, la cortina sale hacia la izquierda o la derecha al azar (`launchCoverReveal`, 0,5 s; con «Reducir movimiento», por fundido). Sin él se queda y explica que hace falta, con la lista de permisos opcionales y un botón a Ajustes ([`LaunchCover`](Freyja/Features/Camera/LaunchCover.swift)), con la caja, los cuerpos, los grises y el efecto Bloom de NoCamera.pxd (`DesignV2StyleSheet.NoCamera`).
2. **Micrófono.** Se pide después de la cámara, pero no es necesario: si falta, el vídeo se graba sin sonido y al empezar a grabar aparece un aviso (`microphoneWarning`), que VoiceOver anuncia.
3. **Fotos y micrófono.** Al arrancar se piden cámara, micrófono y lectura de Fotos, en ese orden; solo la cámara es imprescindible (`NoCamera.pxd` del diseño v2: la cortina lista micrófono, galería y ubicación como opcionales). Sin lectura de Fotos, añadir se pide al primer guardado.
4. **Ubicación.** Apagada por omisión y, por ahora, sin control en la interfaz: el modelo (`setLocationTagging`), el permiso y el guardado están listos, y la fila `locationRow` de [`CaptureSettingsPopover`](Freyja/Features/Camera/CaptureSettingsPopover.swift) espera su sitio. Solo al activarla se pide el permiso ([`LocationTagger`](Freyja/Capture/LocationTagger.swift)). La última ubicación va en el elemento de Fotos de cada foto y vídeo.

Pruebas: `TopBarOptionTests.recordingWithoutMicrophoneWarnsButStillRecords` y `TopBarOptionTests.locationIsOffUntilTurnedOnExplicitly`.

## Recorrido 12: los paneles de parámetro

1. **Apertura.** Cada opción de la hoja que no es un interruptor llama a `showParameterPanel(_:)`: la hoja se cierra y su panel ([`ParameterPanel`](Freyja/Features/Camera/ParameterPanel.swift)) sube desde el borde inferior (`parameterPanelAppear`; con «Reducir movimiento», por fundido). Volver lo cierra y abre otra vez la hoja. Tocar fuera, el gesto de escape de VoiceOver, la hoja, los ajustes de captura o los filtros solo lo cierran.
2. **Una estructura para todos.** Los siete paneles (obturación, balance de blancos, ISO, enfoque, tinte, compensación y apertura) siguen el panel Config del diseño v2 (`DesignV2StyleSheet.Config`), en el sitio de la barra inferior:
   - **Arriba:** «‹» para volver, el título y el botón de fijar (`pin`, amarillo fijado). El título enseña el valor mientras se mueve la rueda; tocarlo deja el valor a la vista.
   - **En medio:** la rueda de marcas, que se desplaza bajo la marca fija del centro (amarilla cuando el valor de la escala es el que manda). Doble toque, o la acción «Restablecer» de VoiceOver, vuelve al valor de partida.
   - **Abajo:** dos huecos de botón redondo para funciones propias del parámetro (`ParameterContextAction`, cero, una o dos por parámetro; sin acción, el hueco no se dibuja). Todavía ningún parámetro tiene: las elige el autor. Debajo, el segmentado de dos huecos con los modos y referencias; con más de dos opciones no crece, sino que se desplaza.
3. **Los botones centrales no son presets numéricos.** Eligen lo que tenga sentido fotográfico para cada parámetro: modos, referencias o estados (`ParameterChipAction`). El elegido lleva el texto en amarillo.

   | Panel | Escala | Botones centrales |
   | --- | --- | --- |
   | Obturación | 1/8000 a 30″; en vídeo, también ángulo de 11,25° a 360° | Foto: Auto y Bulb (modos). Vídeo: Auto, Velocidad y Ángulo (modo y forma de la escala) |
   | Balance de blancos | 2000 a 10 000 K | Auto (modo); Luz de día, Nublado y Tungsteno (referencias de luz) |
   | ISO | 25 a 6400, en tercios | Auto (modo); 100, 400 y 800 (referencias) |
   | Enfoque | Distancia de enfoque, de ∞ a 0,1 m | AF-S, AF-C y MF (modos de enfoque); mover la escala pasa a MF |
   | Tinte | Verde −100 a magenta +100 | Neutro, Verde y Magenta (estados: está elegido el del signo del valor) |
   | Compensación | −3 a +3 EV, en tercios | −1, −0,3, 0 y +1 EV (referencias) |
   | Apertura | f/1,4 a f/16, en tercios | Auto (modo); f/1,8, f/2,8 y f/4 (referencias) |

   Volver a pulsar Auto (o Bulb) regresa al valor manual de la escala. Bulb solo existe en foto: al pasar a vídeo, si estaba elegido, se vuelve a Auto.
4. **Fondo.** Donde la barra queda fuera de la toma, el panel es negro, como el fondo de la cámara, y tapa los controles de la barra. Donde la toma entra en la barra (proporciones altas), un velo negro (`parameterPanelVeilOpacity`) deja ver la imagen. En los dos casos, textos, marcas y botones llevan un halo negro, el de los iconos de la barra superior en negro (`parameterPanelHaloOpacity`, `parameterPanelHaloRadius`).
5. **Estado.** [`ParameterPanels`](Freyja/Features/Camera/ParameterPanels.swift) guarda, por parámetro, modo, valor y candado (obturación, en [`ShutterSettings`](Freyja/Features/Camera/ShutterSettings.swift)), y construye lo que dibuja cada panel (`ParameterPanelContent`). Cada candado bloquea solo su parámetro, salvo a sí mismo. Los valores están en [`ParameterCatalog`](Freyja/DesignSystem/ParameterCatalog.swift) y [`ShutterOptions`](Freyja/DesignSystem/ShutterOptions.swift). Por ahora la captura no lee nada de esto.

Pruebas: `ParameterPanelInteractionTests`, `DesignGridTests` y `SettingsSheetUITests` (obturación y la ISO).

## Recorrido 13: los paneles contextuales

1. **Huecos.** El diseño v2 (Contextual.pxd) tiene cuatro huecos: Main 1 y 2, oscuros, y Special 1 y 2, de cristal claro. Un Special nunca ocupa un hueco Main ni al revés. Cada herramienta aparece mientras se ajusta algo relacionado y se queda si se fija.
2. **Histograma.** Va en Main 1 ([`HistogramPanel`](Freyja/Features/Camera/HistogramPanel.swift)). Sale con los paneles de obturación, ISO, compensación y apertura, y se queda si se fija con el icono de la esquina (el documento pide el icono pero no lo dibuja). Rojo, verde y azul se suman en un solo gráfico de barras gruesas, con la luminancia en gris detrás.
3. **Medida.** Solo mientras se muestra (`CameraSceneStateProvider.wantsHistogram`), la vista Metal mide cada 0,1 s una copia de 96 px de lado de la toma ([`HistogramSampler`](Freyja/Rendering/Histogram.swift)), en sRGB codificado: es la señal de monitorización, no el original. `Histogram.compute` es una función pura con 32 cubos por canal.

Pruebas: `HistogramPanelTests`.

## Rejilla de diseño

Los paneles se maquetan sobre una rejilla de 3 × 3 celdas, y cada celda se divide en 7 × 7 módulos: 21 × 21 módulos sobre la superficie del panel ([`DesignGrid`](Freyja/DesignSystem/DesignGrid.swift)). Cada elemento se coloca en módulos (o en medios módulos, para centrar) y nunca en puntos sueltos. La rejilla solo sirve para diseñar: no se dibuja, el usuario no la ve y no tiene nada que ver con la cuadrícula de encuadre de la toma (recorrido 10). La usan todos los paneles de parámetro, con la misma colocación (`ParameterPanelLayout`); un panel nuevo debe seguirla.

## Respuesta háptica

La regla es una sola respuesta por gesto, en el momento en que el gesto se decide:

| Momento | Respuesta |
| --- | --- |
| Tocar un control momentáneo | Impacto suave y flojo (`touchDownHaptic`) |
| Soltar el obturador (foto, empezar o terminar un vídeo) | Impacto rígido (`shutterHaptic`); el obturador no responde al tocar |
| Cambiar entre Foto y Vídeo | Tic de selección (`captureModeHaptic`) |
| Encender o apagar una opción (macro, nivel) | Rígido al encender, suave al apagar |
| Cruzar el umbral de cierre de la hoja | Tic de selección |
| Cambiar formato o contenedor, elegir un filtro o pasar por una marca de compresión | Tic de selección (`captureSettingChangeHaptic`, `compressionTickHaptic`) |
| Abrir un panel de parámetro, elegir un botón central, restablecer o pasar por una marca de la escala (también con − y +) | Tic de selección (`parameterModeHaptic`, `parameterScaleTickHaptic`) |
| Bloquear o desbloquear un parámetro | Rígido al bloquear, suave al desbloquear (`parameterLockHaptic`, `parameterUnlockHaptic`) |

Los valores están en `CameraMotionTokens` como `HapticToken`. La pantalla los traduce a `.sensoryFeedback` de SwiftUI. El sistema ya los omite si el usuario desactivó la respuesta háptica.

## Iconos y textos nativos

Los iconos del documento son glifos de SF Symbols convertidos en trazado. [`native_glyphs.json`](Tools/design-import/freyja_design/data/native_glyphs.json) dice qué símbolo, grosor y giro sustituye a cada uno. Se identificaron superponiendo cada candidato al trazado y midiendo el solapamiento. El generador comprueba que el código de símbolo coincide con el nombre de la capa.

[`NativeGlyphDrawing`](Freyja/Rendering/NativeGlyphDrawing.swift) dibuja el símbolo con `UIImage(systemName:)` y lo ajusta a la caja de tinta del trazado original. Así se conservan sus proporciones y el resto de la receta (halo, veladura y opacidad) se aplica igual. Los iconos de la pantalla principal se hornean girados un cuarto de vuelta, como en el documento, que está pensado en horizontal. En pantalla giran con el teléfono (recorrido 8). El texto «LIVE» se dibuja con la fuente del sistema, con la altura de mayúscula y el espaciado del trazado. Al medirlo, coincide con SF Pro Display de anchura estándar y no con la condensada; es la tipografía decidida para toda la app.

`reference.py` sigue usando los trazados del documento, así que la fidelidad mide la diferencia de remuestreo entre ambos.

## Organización de las pruebas

Las pruebas siguen los módulos: cada carpeta de `FreyjaTests/` prueba la carpeta homónima de `Freyja/`, y cada archivo cubre un recorrido o un catálogo.

| Carpeta | Archivos | Etiqueta |
| --- | --- | --- |
| [`Features/Camera`](FreyjaTests/Features/Camera) | `ControlPressTests`, `TopIconTests`, `TopBarOptionTests`, `CaptureTests`, `SettingsSheetInteractionTests`, `CaptureSettingsInteractionTests`, `ParameterPanelInteractionTests`, `HistogramPanelTests` | `interaction` |
| [`Rendering`](FreyjaTests/Rendering) | `MainScreenFidelityTests`, `SettingsSheetFidelityTests`, `GalleryThumbnailTests`, `AppStateRenderTests` | `fidelity` |
| [`DesignSystem`](FreyjaTests/DesignSystem) | `TokenMathTests`, `ShapeCatalogTests`, `ControlCatalogTests`, `SettingsSheetLayoutTests`, `CaptureSettingsLayoutTests`, `LensDialGeometryTests`, `CaptureFrameGeometryTests`, `DesignGridTests`, `DesignV2TokenTests` | `designTokens` |
| [`Motion`](FreyjaTests/Motion) | `TimingCurveTests`, `AnimatedValueTests` | `motion` |
| [`FreyjaUITests`](FreyjaUITests) | `CameraControlsUITests`, `CaptureUITests`, `SettingsSheetUITests`, `CaptureSettingsUITests` | — |

Lo compartido está en `Support/`, y ninguna prueba lo repite:

- [`InteractionModelHarness`](FreyjaTests/Support/InteractionModelHarness.swift): el modelo con un reloj manual (`makeInteractionModel`) y una captura simulada que anota las órdenes (`RecordingCapture`).
- [`RenderComparison`](FreyjaTests/Support/RenderComparison.swift): carga de fixtures, regiones con su límite y la comparación RMS (`expectRegionsMatch`).
- [`DocumentContent`](FreyjaTests/Support/DocumentContent.swift): la foto y la miniatura del documento, colocadas como en Pixelmator, para las pruebas de fidelidad.
- [`TestTags`](FreyjaTests/Support/TestTags.swift): las etiquetas de la tabla.
- [`CameraScreenTestCase`](FreyjaUITests/Support/CameraScreenTestCase.swift): arranque de las pruebas de interfaz sin cámara ni Fotos (`-FreyjaBackground none`) y en español.

Las etiquetas permiten ejecutar un subconjunto desde el navegador de pruebas de Xcode, por ejemplo solo `interaction` mientras se toca el modelo. Para ejecutar una suite desde la terminal, usa `xcodebuild test -only-testing:FreyjaTests/<Suite>`. Una prueba nueva va en el archivo de su recorrido; si el recorrido no existe, en uno nuevo con su `@Suite` y su etiqueta.

## Lógica de composición

- **Espacio de color.** Todo se compone y filtra sobre **sRGB codificado (gamma)**, igual que Pixelmator. El `CIContext` usa `extendedSRGB` como espacio de trabajo. La evidencia: con mezcla en gamma, el halo de los iconos recupera exactamente la opacidad guardada (0,50); con mezcla lineal, no.
- **Fusión.** `(1 − a)·Cb + a·clamp(B(Cb, Cs))`. El color de la capa (`Cs`) **no** se recorta, porque la exposición lo lleva por encima de 1; el resultado del modo **sí** se recorta. Sin esta regla, el brillo *screen* de los botones sale 0,14 más claro.
- **Equivalencias** (valor guardado en el .pxd → parámetro real, en puntos):

| Valor | Regla |
| --- | --- |
| Desenfoque de sombra | σ = valor × 0,25 |
| Ancho de trazo | ancho = W × 0,5 |
| CIBloom (forma `s + I·(max(s, blur) − s)`) | σ = radio × 0,5 |
| Tilt-shift: desenfoque máximo | σ = radio × factor de `calibration.json` |
| Tilt-shift: foco | tamaño × 0,5, rampa smoothstep desde R·(1 − T) hasta R |
| CIGaussianBlur | σ = radio × factor de `calibration.json` |
| CIBokehBlur | disco de radio × 0,5, con anillo |
| Degradados de máscara | mezcla al 45,4 % de lineal y smoothstep |

- **Modelos medidos.** No reproducen el algoritmo interno de Pixelmator; reproducen su resultado.
  - Copia esmerilada: gaussiana σ 8 pt en lugar de bokeh + bloom + 3 tilt-shift.
  - Foco de la cúpula: tipo `CISpotLight`.
  - Panel de la hoja de ajustes: en Pixelmator es un vidrio con desenfoque, monocromo y ajustes de luz. Se sustituye por `gris = desplazamiento(x, y) + ganancia(x, y)·luminancia(fondo)`, con dos rejillas bilineales de 3 × 4 ajustadas por mínimos cuadrados ([`settings_sheet_panel.json`](Tools/design-import/freyja_design/data/settings_sheet_panel.json); error 1,31/255).
  - Light leak «LightLeakRigel»: preset propietario con textura interna. Se sustituye por un tinte radial por canal más un punto caliente angular ([`light_leak_rigel.json`](Tools/design-import/freyja_design/data/light_leak_rigel.json)).

## Vocabulario

| Término | Significado |
| --- | --- |
| Lienzo, punto de diseño | El documento mide 720 × 1560 puntos (1440 × 3120 px). Todos los tokens usan puntos con origen arriba a la izquierda; Core Image usa píxeles con y hacia arriba (`DesignSpace` convierte). |
| Cobertura | Imagen blanca premultiplicada con rgb = a = fracción de píxel cubierta por una forma (antialias). |
| Premultiplicado | Color multiplicado por su alfa, como trabaja Core Image. |
| Receta | Pila de capas de un elemento: forma, color, efectos, modo de fusión y opacidad. |
| Cristal esmerilado | Barras y cúpula: copia desenfocada y oscurecida del fondo, recortada por formas negras. |
| Velo | Degradado negro sobre una barra (*scrim*). |
| Cúpula | La forma abovedada del selector de lente. |
| Píldora | El cristal alargado de la barra inferior; hace de fondo del selector Foto/Vídeo. |
| Icono encendido | Icono o interruptor activado: relleno y halo en `activeIconColor` (amarillo); apagado, en blanco. Es igual en la barra superior y en la hoja de ajustes. |
| Rejilla de diseño, módulo | Rejilla de maquetación de los paneles: 3 × 3 celdas de 7 × 7 módulos. No se ve; no es la cuadrícula de encuadre. |
| Pista, marca | Recorrido de los elementos del selector y su paso de 30° (*detent*). |
| Tilt-shift | Desenfoque que crece con la distancia a un punto (radial) o a una recta (lineal). |
| Efecto recortado | Capa de efectos de Pixelmator limitada por la forma de debajo (*clipping mask*). |
| Densidad de máscara | Opacidad que la máscara deja fuera de su forma: 1 − densidad. |
| Horneado | Render único a un bitmap RGBAh para no repetirlo en cada fotograma. |
| Light leak | Tinte cálido del aro del obturador. |

## Localización

La app está en español y en inglés y usa el idioma del dispositivo. Los textos se escriben en español en el código (`String(localized:)`, `Text`, `accessibilityLabel`) y se traducen en [`Localizable.xcstrings`](Freyja/Localizable.xcstrings). Los textos de los permisos (`NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSLocationWhenInUseUsageDescription`) se traducen en [`InfoPlist.xcstrings`](Freyja/InfoPlist.xcstrings). El idioma de desarrollo es el inglés, así que es el de reserva para cualquier otro idioma; por eso cada clave lleva la traducción inglesa explícita. Las pruebas de interfaz arrancan en español (`-AppleLanguages (es)`) porque comprueban textos.
