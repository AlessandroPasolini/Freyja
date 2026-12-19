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
