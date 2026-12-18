# Freyja · app de iOS

Freyja es una app de iOS solo para iPhone, en vertical (iOS 27.2 o posterior, SwiftUI + Core Image + Metal). No tiene versión para iPad, Mac ni visionOS, y el proyecto no las ofrece como destino. Reproduce sobre la cámara en vivo la interfaz de cámara diseñada en Pixelmator Pro (`Design/Cámara copia.pxd`). Hace con Core Image los mismos efectos del documento: cristal esmerilado, cúpula iluminada, botones de cristal y halo del obturador. Hace fotos y graba vídeos con sonido usando la cámara trasera y el micrófono, y los guarda en Fotos. La píldora de cristal hace de fondo del selector Foto/Vídeo y el zoom se cambia pellizcando o arrastrando sobre la cúpula, que muestra una escala con las lentes del iPhone (0,5× 13 mm, 1× 24 mm, 2× 48 mm y el teleobjetivo) y cambia de lente sola. El botón de la galería muestra la última foto o vídeo de Fotos. El botón izquierdo de la barra inferior abre los ajustes de captura (`Design/Ajustes.pxd`): formato, contenedor y compresión, por ahora sin efecto en lo que se guarda. La interfaz es vertical. Los iconos, dibujados en el documento para el teléfono en horizontal, giran con la orientación del iPhone. Los iconos de la barra superior se oscurecen al pulsarlos y cada pulsación pasa a su siguiente opción: filtros de Apple, cuadrícula (3 × 3, 5 × 5 y áurea), once proporciones de toma, flash (automático, al disparar o linterna) y Live Photo. Fuera de su opción por omisión se encienden en amarillo, halo incluido (la linterna, en rojo). La hoja de ajustes crece desde la píldora Foto/Vídeo, lleva encima los perfiles Photo · Cinema · Press y tiene diez opciones que se recorren deslizando por filas de tres: obturación, balance de blancos, ISO, enfoque, tinte, compensación, apertura, macro, nivel y zebra. Macro, nivel y zebra son interruptores que, como todos los de la app, se ven blancos apagados y amarillos encendidos, con el color y el halo de los iconos de la barra superior. Las otras siete abren su panel de parámetro en la barra inferior con el panel Config del diseño v2: volver, título que enseña el valor, fijar, una rueda de marcas que se reinicia con doble toque, dos huecos para funciones propias del parámetro (todavía vacíos) y un segmentado con modos y referencias (Auto, AF-C, Luz de día, Neutro). Con los de exposición aparece un histograma, que se puede fijar. Por ahora no cambian la captura. Los filtros se eligen en un carrusel que ocupa la barra inferior. En modo vídeo, el obturador pasa a ser el botón de grabar; grabando, se convierte en detener, el botón izquierdo pausa y el tiempo va en la píldora. El obturador también se oscurece, sin cambiar de tamaño. La interfaz está en español y en inglés, según el idioma del dispositivo.

Para revisar el sistema, empieza por el mapa de módulos. Después sigue uno de los recorridos: un fotograma desde la cámara hasta la pantalla, una pulsación, el selector Foto/Vídeo y el zoom, una foto o un vídeo, la orientación, la hoja de ajustes, los paneles de parámetro, los ajustes de captura o el camino del .pxd a los tokens. Los paneles se maquetan sobre una rejilla de diseño de 3 × 3 celdas de 7 × 7 módulos, descrita en la arquitectura. Cada recorrido enlaza su implementación y sus pruebas. [Arquitectura y recorridos](ARQUITECTURA.md)

Hacia dónde va el proyecto está en el documento maestro [`FREYJA_SPEC.md`](FREYJA_SPEC.md): el diseño que hay que seguir al pie de la letra, las capacidades reales de iOS y del hardware (verificadas a diciembre de 2026), la clasificación de formatos y códecs, la arquitectura modular prevista y el plan por fases. Está escrito para que una persona o un agente sin contexto pueda razonar sobre él.

## Estado

- **Hecho:** la interfaz completa del diseño (pantalla principal, hoja de ajustes, paneles de parámetro y ajustes de captura), fotos HEIF/JPEG y vídeo con sonido guardados en Fotos, zoom con cambio de lente, filtros, proporciones, flash y Live Photo.
- **Todavía sin efecto en la captura:** los paneles de parámetro y los ajustes de captura. El vídeo se graba desde la vista previa, de forma provisional.
- **Siguiente:** fase F0 de [`FREYJA_SPEC.md`](FREYJA_SPEC.md) (módulo de capacidades del dispositivo) y fase F1 (control manual, RAW y niveles No-Fusion).
- **Tipografía:** la fuente del sistema, SF Pro Display de anchura estándar.

## Arranque local

Necesitas Xcode 27.2 o posterior; el objetivo de despliegue es iOS 27.2. Abre `Freyja.xcodeproj`, elige el esquema `Freyja` y ejecútalo:

- **En un iPhone:** al arrancar pide cámara, micrófono y lectura de Fotos (solo la cámara es imprescindible) y compone la interfaz sobre la cámara trasera. La galería muestra el último elemento de Fotos. Sin permiso de Fotos, guarda en la carpeta de Freyja en Archivos.
- **En el simulador, o sin permiso de cámara:** la interfaz se compone sobre negro. La foto del documento ya no forma parte de la app; solo la usan las pruebas de fidelidad, desde `FreyjaTests/Fixtures`.
- **Galería:** muestra la última foto hecha con Freyja, recortada al centro. No pide leer Fotos; si el usuario ya dio ese acceso en Ajustes, muestra el elemento más reciente de la fototeca (foto o vídeo).

Para arrancar sin cámara ni Fotos, añade el argumento de lanzamiento `-FreyjaBackground none`. Las pruebas de interfaz lo usan.

La fidelidad se mide contra el render que Pixelmator guardó dentro del .pxd. El estado del documento (selector visible, en reposo, nada pulsado) queda a 2,5/255 de error RMS en el renderer de referencia. El detalle por región está en [el informe de calibración](Design/calibration-report.json) y en [la imagen comparativa](Design/calibration-comparison.png).

## Diseño y tokens

Los valores visuales salen del .pxd y se generan; no se escriben a mano.

- [`CameraStyleSheet.swift`](Freyja/DesignSystem/Generated/CameraStyleSheet.swift) contiene las recetas de cada elemento.
- [`CameraShapePaths.swift`](Freyja/DesignSystem/Generated/CameraShapePaths.swift) contiene las formas etiquetadas con su trazado exacto, y para iconos y textos el SF Symbol o la fuente del sistema que los sustituye.
- [`SettingsSheetStyleSheet.swift`](Freyja/DesignSystem/Generated/SettingsSheetStyleSheet.swift) contiene la hoja de ajustes de `CámaraMenú.pxd`: panel, asa y las nueve opciones.
- [`CaptureSettingsStyleSheet.swift`](Freyja/DesignSystem/Generated/CaptureSettingsStyleSheet.swift) contiene el globo de ajustes de captura de `Ajustes.pxd`: globo y cola, halo, textos, filas con menú y el deslizador de compresión con sus marcas.
- [`camera-style-sheet.json`](Design/camera-style-sheet.json) es la misma hoja de estilos para herramientas fuera de Swift.

Las decisiones de interacción, que no están en el documento, viven en [`CameraMotionTokens.swift`](Freyja/DesignSystem/CameraMotionTokens.swift): curvas, duraciones, oscurecimiento y escala al pulsar, color de los iconos encendidos, giro de los iconos, límite del zoom, límites de la hoja y respuestas hápticas.

Para regenerar:

1. Copia los documentos a `Design/Cámara copia.pxd`, `Design/CámaraMenú.pxd` y `Design/Ajustes.pxd`; git los ignora por tamaño.
2. Prepara el entorno de Python una vez.
3. Ejecuta el generador.

```sh
bash Tools/verify.sh setup
Tools/.venv/bin/python Tools/design-import/generate.py
```

El generador también exporta a `FreyjaTests/Fixtures` el render de Pixelmator, la foto y la miniatura del documento; las pruebas de fidelidad los colocan como en Pixelmator. Las equivalencias entre los valores guardados en el .pxd y los parámetros reales se miden con `Tools/design-import/calibration/calibrate.py`. Están descritas en [la lógica de composición](ARQUITECTURA.md#lógica-de-composición).

### Icono

El icono es de una sola talla: un PNG de 1024 × 1024 por apariencia (claro y oscuro) en [`AppIcon.appiconset`](Freyja/Assets.xcassets/AppIcon.appiconset). Xcode genera a partir de él todos los tamaños de iOS. La variante tintada se deja vacía; iOS la deriva del icono claro.

Las exportaciones originales están en `Design/AppIcon/` con la máscara redondeada y el brillo de borde ya aplicados. iOS no admite transparencia en el icono y pone su propia máscara, así que [`full_bleed_icon.py`](Tools/app-icon/full_bleed_icon.py) los convierte en cuadrados opacos: quita el borde horneado y prolonga el degradado del fondo hasta las esquinas. Conserva el perfil de color de cada exportación (Display P3 en el claro, sRGB en el oscuro). Si cambias el icono, exporta de nuevo a `Design/AppIcon/` y vuelve a ejecutarlo; la orden está en la cabecera del script.

## Contratos y dependencias

- **Módulos.** Cada carpeta de `Freyja/` es un módulo: `App`, `Features/Camera`, `Rendering`, `Capture`, `DesignSystem` y `Motion`. Sus pruebas viven en la carpeta homónima de `FreyjaTests/`, un archivo por recorrido, con las ayudas comunes en `Support/` ([organización de las pruebas](ARQUITECTURA.md#organización-de-las-pruebas)).
- **Lista de accesos.** [La lista de accesos](Tools/module-access.json) indica, para cada módulo, qué frameworks importa, qué otros módulos nombra y por qué. Para añadir una dependencia, documenta el motivo en `reasons` y amplía la lista. `bash Tools/verify.sh boundaries` comprueba imports y referencias a tipos.
- **Render.** El render solo conoce `CameraSceneState`: presentación y giro del selector, pulsaciones, iconos encendidos, giro de los iconos y la hoja de ajustes, con las curvas ya aplicadas. No conoce gestos ni la vista; la pantalla le entrega ese estado a través de `CameraSceneStateProvider`.
- **Concurrencia.** El target aísla en `MainActor` por defecto. Los tipos de datos puros se marcan `nonisolated`, y la captura de cámara también, porque AVFoundation entrega los fotogramas en su propia cola.
- **Pareja Swift–Python.** El renderer de referencia de Python ([`reference.py`](Tools/design-import/calibration/reference.py)) replica operación por operación al renderer Swift. Un cambio en uno exige el mismo cambio en el otro y una nueva medición.
- **Accesibilidad.** Cada control tiene etiqueta e identificador (`camera.<control>`). Los iconos de la barra superior son interruptores y dicen si están activados. El obturador cambia de etiqueta en modo vídeo («Grabar vídeo» o «Detener grabación»). Con «Reducir movimiento», la hoja y los ajustes de captura aparecen por fundido y los iconos cambian de orientación por fundido en lugar de girar.
- **Localización.** Todo texto visible o leído por VoiceOver se escribe en español en el código y se traduce en [`Localizable.xcstrings`](Freyja/Localizable.xcstrings), con español e inglés. Los textos de los permisos están en [`InfoPlist.xcstrings`](Freyja/InfoPlist.xcstrings). La app usa el idioma del dispositivo; si no es ninguno de los dos, usa el inglés (idioma de desarrollo). Cualquier texto nuevo necesita sus dos traducciones.
- **Recuperación.** Sin cámara (simulador) la interfaz se compone sobre negro y el obturador no guarda nada. Sin permiso de cámara, la cortina negra del arranque se queda y explica que hace falta. Sin permiso de micrófono, los vídeos se graban sin sonido y la app lo avisa al grabar. La ubicación en los metadatos está preparada pero todavía no se puede activar desde la interfaz; nunca se pide su permiso al arrancar. Sin permiso de Fotos, las capturas van a la carpeta de Freyja en Archivos y la galería muestra la última foto de la sesión.

## Verificación

| Comando | Resultado |
| --- | --- |
| `bash Tools/verify.sh boundaries` | Comprueba imports y referencias entre módulos contra la lista de accesos. |
| `bash Tools/verify.sh tokens` | Falla si algún archivo generado no coincide con el .pxd. Sin el .pxd en `Design/`, avisa y no comprueba. |
| `bash Tools/verify.sh build` | Compila la app para el primer iPhone disponible en el simulador (`SIMULATOR_ID` lo fuerza). |
| `bash Tools/verify.sh test` | Ejecuta las pruebas unitarias y de interfaz. Incluyen la fidelidad del render frente a Pixelmator y los valores de los tokens frente a Python. |
| `bash Tools/verify.sh all` | Ejecuta límites, tokens y pruebas. |
| `Tools/.venv/bin/python Tools/design-import/calibration/calibrate.py metrics` | Mide el renderer de referencia por región y reescribe el informe y la imagen comparativa. |
