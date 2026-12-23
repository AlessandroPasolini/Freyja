# Perfilado

Cómo grabar trazas de Instruments que sirvan para comparar versiones del render. Las cifras de una build Debug no valen: Swift sin optimizar multiplica el coste de los bucles en CPU (por ejemplo, el cálculo de la caja de tinta de los símbolos).

## Build

- **Product ▸ Profile (⌘I)** compila en Release. El esquema está versionado y usa Release en la acción Profile.
- *Profile* usa los argumentos de *Run* (*Use the Run action's arguments*). Antes de grabar, comprueba en *Edit Scheme ▸ Run ▸ Arguments* que no quede ningún `-Freyja… NO` marcado: la traza mediría la app sin esa optimización.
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

Cada optimización tiene un interruptor (`RenderOptimizations`, en `Freyja/Rendering/RenderOptimizations.swift`). La app arranca con `RenderOptimizations.appDefault`; las pruebas de fidelidad usan `none`, el render de referencia que replica `reference.py`.

### Lo que dijo la traza del iPhone 16 (19/12/2026)

Las cuatro trazas de esa tarde (`MA-NO`, `MA-YES`, `Time-NO`, `Time-YES`) son de una build **Debug de main**:
- el render iba aún en el hilo principal;
- no tenían los interruptores, así que «YES» y «NO» son el mismo código.

No miden la fase 1, pero las de *Metal System Trace* traen el *Shader Timeline* del iPhone 16, y con él se decidió la fase 2:

| Qué | Dato |
|---|---|
| Fotogramas (últimos 5,4 s de MA-NO) | ~45 fps; intervalo p50 17 ms, p95 49 ms, máximo 63 ms |
| GPU de Freyja por fotograma | media 7,2 ms, p95 18,2 ms, máximo 21,8 ms; 42 % de ocupación |
| Fotogramas con imagen nueva de la cámara | 15,6 ms de GPU (p50); escriben 47 intermedios |
| Fotogramas sin imagen nueva | 3,5 ms (p50); Core Image reutiliza los intermedios en caché |
| Cadena de iconos (sourceOver ×N con el light leak) | 40 % del tiempo de shaders |
| Controles de cristal (blendLayer ×9) y desenfoque variable del obturador | 31 % |
| Cristal esmerilado y velos | 16 % |
| Conversión de color de la imagen de la cámara | 7 % |
| Todos los desenfoques gaussianos (reduce, blur, upsample) | < 0,5 % |
| Hilo principal (Time-*) | 2 hangs de 1,3–1,4 s al arrancar; ~170 posibles retrasos de interacción de hasta 100 ms |

Lo que más cuesta no son los desenfoques, sino las mezclas que Core Image fusiona en un kernel sobre la pantalla entera: cada píxel lee todas las capas. Las capas horneadas ya iban recortadas a su caja (texturas de 64 a 400 px), así que recortarlas no ganaría nada. Los 24 MiB por superficie son los intermedios de Core Image a pantalla completa en RGBAh (1216×2560×8 B), que los intermedios de 8 bits reducen a la mitad.

### Lo que dijo la traza con las cajas (iPhone 16, 22/12/2026)

`FreyjaControlBoxes` con los controles, sus iconos y el obturador, aún sin la rueda ni la hoja. Cámara quieta a 30 fps, tramo de 3 s, media por fotograma:

| | Sin cajas (`Metal-Default`) | Con cajas (`Default`) |
|---|---|---|
| GPU, fotograma completo | 18,9 ms | 10,0 ms |
| Solo los shaders | 14,4 ms | 4,5 ms |
| Shaders de controles, iconos y obturador | 10,6 ms | ~1,7 ms |

- Es una traza de cada. Con cajas, la GPU pasó cerca del 10 % del tiempo a una frecuencia algo mayor.
- Con las cajas encendidas, apagar la fusión de iconos y la caché sube los shaders de 4,5 a 5,7 ms.
- Lo más caro pasó a ser el tramo final del recorrido, atribuido a la rueda del zoom (~17 ms por fotograma), y la hoja de ajustes (~15 ms), que mezclaban sus capas en la pantalla entera. Por eso van ahora también en cajas.

Con la rueda y la hoja también en cajas (`Default-Wheel`, misma noche), media por fotograma frente a `Default`:

| | GPU antes | GPU ahora | Shaders antes | Shaders ahora |
|---|---|---|---|---|
| Hoja de ajustes | 14,8 ms | 10,1 ms | 10,4 ms | 3,5 ms |
| Rueda del zoom | 16,0 ms | 11,0 ms | 9,5 ms | 6,0 ms |

- En la rueda solo cuentan los fotogramas que la recalculan entera; los demás reutilizan intermedios de la caché.
- Con la hoja abierta, la GPU fue algo más rápida de reloj en la segunda traza: parte de su mejora viene de ahí.
- De media todo cabe en 16,7 ms (60 fps); aún se pasan fotogramas sueltos, sobre todo al abrir la hoja.
- Lo que más cuesta ahora es el cristal esmerilado con los velos y la conversión de color de la cámara.

### Interruptores

| Interruptor (clave de `UserDefaults`) | Qué hace | En la app | ¿Exacto? |
|---|---|---|---|
| `FreyjaRenderOnlyOnChange` | Salta el fotograma si no hay imagen nueva de la cámara, ni cambio del estado de escena o de la foto de la galería, ni horneados pendientes. Las animaciones y los gestos cambian el estado, así que se siguen dibujando a 60 fps. | Encendido | Sí: 0,000 |
| `FreyjaShutterInputCrop` | Los efectos del obturador reciben solo su zona más 3,5 σ de cada desenfoque. | Encendido | Sí: 0,000 |
| `FreyjaMergeNormalLayers` | Los iconos quietos (capas normales, source-over, que es asociativo) se hornean juntos por filas en la cola de horneado, por estado y orientación, y se componen con una lectura por fila. Los que se animan, al pulsar, encenderse o girar, o los que esperan su símbolo, se dibujan aparte. Overlay, trama y luminosidad no se fusionan porque no son asociativos. | Encendido | Redondeo: 0,019 |
| `FreyjaLiveIntermediateCache` | Caché de intermedios en el contexto del vídeo en vivo. La fase 1 la había quitado, pero la traza muestra que abarata 4 veces los fotogramas sin imagen nueva, que durante una animación de la interfaz son la mitad. | Encendido | Sí: 0,000 |
| `FreyjaReducedIntermediates` | Intermedios RGBA8 en lugar de RGBAh en el contexto del vídeo en vivo. | Encendido (aceptado) | No: 0,751 |
| `FreyjaControlBoxes` | Las mezclas de cada control de cristal, con su miniatura y su icono, y las del obturador (pila, efectos desenfocados y velo) se calculan solo en su caja: la unión de sus capas, que ya traen el margen del halo, a píxeles enteros. Cada caja es un intermedio que se pone encima con source-over. Los iconos que no van sobre un solo control, como los de la barra superior, siguen por filas. La rueda del zoom compone todas sus marcas y textos en una caja. La hoja de ajustes va en otra y, dentro de ella, cada opción en la suya. El light leak sigue a pantalla completa. | Encendido | Redondeo: 0,019 |
| `FreyjaSharedBlurPyramid` | Pirámide de desenfoque compartida a resolución reducida. | Sin implementar, a propósito: los desenfoques son menos del 0,5 % de la GPU | — |

Para apagar uno en la app, añade en *Edit Scheme ▸ Run ▸ Arguments* el argumento con `NO`, por ejemplo `-FreyjaMergeNormalLayers NO`. Una clave que no está deja el valor de `appDefault`. En una traza de Instruments van en *Recording Options ▸ Arguments*.

### Banco de pruebas

```sh
xcodebuild -project Freyja.xcodeproj -scheme Freyja -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:FreyjaTests/RenderOptimizationBench test
```

`RenderOptimizationBench` (etiqueta `benchmark`) renderiza el estado del documento a 2×:
- sin optimizaciones;
- con cada una por separado;
- con todas;
- con las de la app.

Para cada configuración imprime el RMS por región frente a Pixelmator, el RMS frente al render sin optimizaciones y la mediana del tiempo de GPU, medidas por turnos.

El banco falla en dos casos:
- si una optimización exacta cambia un píxel. La fusión de iconos y las cajas admiten 0,05/255 de redondeo cada una;
- si cualquier configuración supera el límite de una región en las pruebas de fidelidad: 4/255 en general, 6/255 en la cúpula, el obturador y los iconos.

**Medida en el simulador (iPhone 18 Pro, iOS 27.3, 22/12/2026; sin las cajas, igual que en iOS 27.2):**

| Configuración | RMS frente al actual | Barra superior (límite 4) | Obturador (límite 6) | Total |
|---|---|---|---|---|
| ninguna | 0,000 | 3,895 | 3,595 | 2,931 |
| RenderOnlyOnChange, ShutterInputCrop, LiveIntermediateCache, SharedBlurPyramid | 0,000 | 3,895 | 3,595 | 2,931 |
| MergeNormalLayers | 0,019 | 3,894 | 3,596 | 2,931 |
| ControlBoxes | 0,019 | 3,894 | 3,596 | 2,931 |
| ReducedIntermediates | 0,751 | 3,896 | 4,063 | 3,004 |
| por omisión de la app, con las cajas | 0,751 | 3,896 | 4,064 | 3,004 |

`ControlBoxTests` mide lo que no sale en el estado del documento. Las cajas frente al render sin ellas dan 0,020–0,022 en la rueda del zoom y 0,024–0,027 en la hoja, quietas y en movimiento. La hoja frente a `CámaraMenú.pxd` queda en 7,552 (7,551 sin cajas; límite 8,5).

El tiempo de GPU del simulador no sirve: va de 9 a 98 ms entre configuraciones que hacen el mismo trabajo. Además, el banco compone una imagen fija, que no puede mostrar lo que ganan la caché ni componer solo con cambios.

### La siguiente traza de comprobación

1. Abre `Freyja.xcodeproj` en `main`, con el iPhone 16 como destino.
2. *Product ▸ Profile* (⌘I). Compila en Release; confirma en *Edit Scheme ▸ Profile* que *Build Configuration* es *Release*.
3. Plantilla *Metal System Trace*, con *Shader Timeline* y *GPU Counters* en *Recording Options*. Graba en modo *Immediate*, no *Windowed*: el modo con ventana solo guarda los últimos segundos.
4. Recorrido de unos 30 s:
   - 5 s quieto;
   - abrir y cerrar la hoja de ajustes;
   - pulsar el flash y Live;
   - girar el teléfono;
   - girar la rueda del zoom;
   - hacer una foto.
5. Una traza con todo por omisión, sin argumentos `-Freyja…` marcados en *Edit Scheme ▸ Run ▸ Arguments*. Se compara con `Default-Wheel` (22/12/2026). Deja la hoja abierta y quieta 3 s, y gira la rueda del zoom sin parar otros 3 s.
6. Para comprobar que es la build buena: en la traza tiene que aparecer el hilo `Freyja.render`, los *Points of Interest* «Componer» y «Render CI», y ningún `Freyja.debug.dylib`.
