# Perfilado

Cómo grabar trazas de Instruments que sirvan para comparar versiones del render. Las cifras de una build Debug no valen: Swift sin optimizar multiplica el coste de los bucles en CPU (por ejemplo, el cálculo de la caja de tinta de los símbolos).

## Build

- **Product ▸ Profile (⌘I)** compila en Release. El proyecto no versiona el esquema: el que genera Xcode ya usa Release en la acción Profile. Si tienes un esquema propio, comprueba en *Edit Scheme ▸ Profile ▸ Build Configuration* que diga **Release**.
- Graba siempre en el iPhone, no en el simulador.

## Plantillas

Graba cada plantilla por separado: juntas se estorban y el fichero crece mucho.

1. **Time Profiler + Hangs**
   - Hangs con el umbral *Include All Potential Interaction Delays (>33 ms)*.
   - Añade el instrumento **Points of Interest**: los intervalos de la app (abajo) aparecen ahí.
2. **Metal System Trace**
   - En el inspector del instrumento *Metal Application*, activa **GPU Counters** (un conjunto de contadores, p. ej. *Performance Limiters*) y **Shader Timeline**. Sin ellos solo se ve cuánto dura cada encoder, no qué kernel cuesta.
   - Añade también **Points of Interest**.

## Duración y modo de grabación

- **30 s como máximo.** Para que el fichero no ocupe decenas de GB, usa el modo **Immediate** o **Windowed** (*File ▸ Recording Options*), no *Deferred*.
- Instruments deja temporales grandes si una grabación se corta mal: `…/C/com.apple.dt.Instruments/path_manager/xrtmp__*` y `…/T/instruments*.ktrace`, dentro de `/private/var/folders`. Con Instruments cerrado se pueden borrar.

## Recorrido

El mismo en todas las trazas, para poder compararlas:

1. Arranque en frío hasta ver la cámara (3–4 s quietos).
2. Abrir la hoja de ajustes, encender y apagar dos opciones y cerrarla.
3. Cambiar flash, filtro y proporción en la barra superior (iconos nuevos).
4. Hacer dos fotos.
5. Abrir un panel que muestre el histograma y dejarlo 3 s.

## Intervalos de la app (Points of Interest)

| Intervalo | Dónde |
|---|---|
| `sceneState` | Cada refresco, en el hilo principal |
| `Componer`, `Render CI`, `Present` | Cada fotograma, en el hilo de render (`Freyja.render`) |
| `Hornear escena`, `Hornear icono`, `Hornear glifo de opción`, `Hornear capa` | Horneados de capas estáticas, casi todos en la cola `Freyja.horneado` |
| `Histograma` | Muestreo del histograma |
| `PhotoLook`, `Miniatura de la captura` | Procesado de cada foto y su miniatura |

El command buffer de cada fotograma se llama `Freyja fotograma` en Metal System Trace.

## Fase 2: optimizaciones del render

Cada optimización tiene un interruptor (`RenderOptimizations`), apagado por omisión. Con todos apagados el render es el de siempre.

### Interruptores

| Interruptor (clave de `UserDefaults`) | Qué hace | Estado | ¿Exacto? |
|---|---|---|---|
| `FreyjaRenderOnlyOnChange` | Salta el fotograma si no hay fotograma nuevo de cámara, ni cambio de estado de escena o de foto de galería, ni horneados pendientes. | Hecho | Sí: no cambia ninguna imagen, solo cuántas se componen. |
| `FreyjaSharedBlurPyramid` | Una pirámide de desenfoque a resolución reducida para el cristal, la luz de la cúpula y los efectos del obturador. | Solo el interruptor | — |
| `FreyjaShutterInputCrop` | Los efectos del obturador (brillo y desenfoque variable) reciben solo su zona más 3,5 σ de cada desenfoque, no la pantalla entera. | Hecho | Sí: 0,000/255 frente al render actual. |
| `FreyjaMergeNormalLayers` | Hornear juntas las capas normales consecutivas de cada control de cristal. | Solo el interruptor | — |
| `FreyjaReducedIntermediates` | Intermedios RGBA8 en lugar de RGBAh en el contexto del vídeo en vivo. | Hecho | No: 0,75/255 de RMS frente al render actual. |

Para encenderlos en la app, añade argumentos de lanzamiento en *Edit Scheme ▸ Run ▸ Arguments*, por ejemplo `-FreyjaShutterInputCrop YES`. En una traza de Instruments, ponlos en *Recording Options ▸ Arguments*.

### Banco de pruebas

```sh
xcodebuild -project Freyja.xcodeproj -scheme Freyja -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:FreyjaTests/RenderOptimizationBench test
```

`RenderOptimizationBench` (etiqueta `benchmark`) renderiza el estado del documento a 2× sin optimizaciones, con cada una por separado y con todas a la vez. Para cada configuración imprime en el registro de la prueba:
- el RMS por región frente a la referencia de Pixelmator;
- el RMS frente al render sin optimizaciones;
- la mediana del tiempo de GPU del command buffer (`gpuEndTime − gpuStartTime`), con las configuraciones medidas por turnos.

Para medir en un iPhone, cambia el destino a `platform=iOS,id=<udid>`.

**Umbral aceptable:**
- Ninguna región puede superar su límite de las pruebas de fidelidad (`MainScreenFidelityTests.regions`): 4/255 en general, 6/255 en la cúpula, el obturador y los iconos.
- Una optimización que se presente como exacta debe dar 0 frente al render actual.

El banco falla si un interruptor sin efecto sobre una imagen fija cambia el render, o si el recorte del obturador sale de los límites.

**Medida en el simulador (iPhone 18 Pro, iOS 27.2, 18/12/2026):** el tiempo de GPU del simulador no es representativo. Las configuraciones que aún no hacen nada dan entre 9,9 y 16,3 ms, cuando hacen exactamente el mismo trabajo, así que el ruido es de ±40 %.

| Configuración | GPU ms | RMS frente al actual | Peor región frente a Pixelmator |
|---|---|---|---|
| ninguna | 16,3 | 0,000 | Barra superior 3,895 (límite 4) |
| RenderOnlyOnChange | 15,8 | 0,000 | igual |
| SharedBlurPyramid (sin implementar) | 10,4 | 0,000 | igual |
| ShutterInputCrop | 11,2 | 0,000 | igual |
| MergeNormalLayers (sin implementar) | 9,9 | 0,000 | igual |
| ReducedIntermediates | 10,8 | 0,751 | Barra superior 3,896; obturador 4,06 (límite 6) |
| todas | 8,6 | 0,751 | Barra superior 3,896 |

### Qué hace falta para decidir

1. **Una traza Release en el iPhone 16** con *Metal System Trace* + *GPU Counters* + *Shader Timeline* + *Points of Interest*, siguiendo el recorrido de arriba:
   - una con todos los interruptores apagados;
   - otra con `-FreyjaRenderOnlyOnChange YES -FreyjaShutterInputCrop YES`.

   Con ellas se ve qué kernels pesan (desenfoques del cristal, del obturador o mezclas) y si la pirámide compartida o la fusión de capas merecen implementarse.
2. **El banco ejecutado en el iPhone,** con el destino del dispositivo, para tener tiempos de GPU reales por configuración.
3. **Una decisión sobre `FreyjaReducedIntermediates`:** cambia 0,75/255 de media y queda dentro de los límites. ¿Se acepta esa pérdida en la vista previa, que nunca entra en los originales?
