# Diseño

`Cámara copia.pxd` es la fuente de la pantalla principal: un documento de Pixelmator Pro 5 con 68 capas. `CámaraMenú.pxd` añade la hoja de ajustes sobre una captura aplanada de esa pantalla, a 1,4× (1008 × 2184 pt). `Ajustes.pxd` es el globo de ajustes de captura, dibujado sobre un fondo de color para ver su transparencia. No se versionan por tamaño; cópialos aquí con esos nombres para regenerar los tokens o recalibrar.

| Archivo | Qué es |
| --- | --- |
| `Cámara copia.pxd` | Documento original. Ignorado por git. |
| `CámaraMenú.pxd` | Documento de la hoja de ajustes. Ignorado por git. |
| `Ajustes.pxd` | Documento del globo de ajustes de captura. Ignorado por git. |
| `settings-sheet-report.json` | Error por región de la hoja de ajustes. Lo escribe `calibrate.py sheet`. |
| `settings-sheet-comparison.png` | Render de Pixelmator de la hoja, réplica y diferencia ×4. |
| `camera-style-sheet.json` | **Generado.** La hoja de estilos completa: 41 formas etiquetadas con su `pathData`, recetas y calibración, y en `captureSettings` el globo de ajustes de captura con el trazado de su cola (`tailPathData`). Para herramientas fuera de Swift. |
| `calibration-report.json` | Error por región del renderer de referencia frente al render de Pixelmator, en niveles de 8 bits. Lo escribe `calibrate.py metrics`. |
| `calibration-comparison.png` | Render de Pixelmator, réplica y diferencia ×4, en ese orden. |
| `v2/` | Diseño v2: copia de la carpeta «Freyja Pantallas» del autor (.pxd y .png a tamaño completo). Ignorada por git. `generate.py` lee de aquí `DesignV2StyleSheet.swift`; las capas, con nombres genéricos, se nombran por su id en `freyja_design/v2.py`. |
| `v2-previews/` | Vistas reducidas (600 × 1300) de cada pantalla del v2, versionadas, para consultar sin los documentos. |
| `grabar.pxd` | Botón de grabar del modo vídeo, del autor. Ignorado por git. |
| `RecordButton/` | Exportación de `grabar.pxd` y el script que la recorta a su círculo (quita las marcas que el efecto deja en los bordes del lienzo) para `RecordButton.imageset`. |
| `AppIcon/` | Exportaciones originales del icono, claro y oscuro, con máscara y borde. La app usa la versión a sangre completa que genera `Tools/app-icon/full_bleed_icon.py`. |

El .pxd guarda dentro su propio render (`QuickLook/Preview.heic`, 1440 × 3120). Es la referencia de toda la calibración y de las pruebas de fidelidad; el generador lo copia a `FreyjaTests/Fixtures/PixelmatorReference.heic`. El de `CámaraMenú.pxd` está en Display P3; el generador lo pasa a sRGB y lo copia a `SettingsSheetReference.heic`, junto con la captura de fondo (`SettingsSheetBackground.jpg`). La foto y la miniatura de `Cámara copia.pxd` también van a `FreyjaTests/Fixtures` (`ReferencePhoto.jpg`, `GalleryThumbnail.png`) y no a la app: la app solo muestra la cámara y la fototeca, y las pruebas de fidelidad necesitan el contenido del documento para comparar con su render.
