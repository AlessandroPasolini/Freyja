# Guía de tareas · Freyja

> Lista de trabajo para el autor, derivada de [`FREYJA_SPEC.md`](FREYJA_SPEC.md). Tiene tres partes:
>
> - **A. Decisiones**: lo que solo tú puedes decidir.
> - **B. Diseño en Pixelmator**: cada superficie que falta. Para cada una se explica, sin dar nada por sabido, qué es, cómo lo resuelven las cámaras de verdad (la convención), qué se ha hecho para romperla con sentido (la subversión), una propuesta para Freyja y la lista exacta de lo que debe contener el .pxd.
> - **C. Trabajo técnico por fases**: lo puede hacer un agente; tú revisas.
>
> Marca cada casilla al terminar. El orden recomendado está en la sección D.

---

## A. Decisiones (rápidas, desbloquean todo lo demás)

Cada una lleva la recomendación de `FREYJA_SPEC.md` §17. Basta con escribir «sí» o la alternativa al lado.

- [x] **A1 · ¿Se publicará en la App Store?** Si es así, no se puede usar código GPL y conviene evitar LGPL (FFmpeg, LibRaw). *Recomendación: asumir que sí desde ya.* **Decidido (18/12/2026):** Sí, se publicará en la App Store: nada de GPL y se evita LGPL.
- [x] **A2 · ¿Dónde se guarda por defecto?** *Recomendación: PHOTO → Fotos; PRESS → Fotos + carpeta en Archivos (la necesita para los hashes y los sidecars); CINEMA → a elegir (interno o SSD).* **Decidido (18/12/2026):** Se acepta la recomendación.
- [x] **A3 · ¿En vídeo se graba el sensor completo, con la proporción como guía, o recortado?** En cine se graba completo y se encuadra con guías; así se puede recolocar en el montaje. *Recomendación: completo + guía en CINEMA; recortado en PHOTO/PRESS si es vídeo rápido.* **Decidido (18/12/2026):** Por omisión se graba recortado a la proporción elegida; en CINEMA, sensor completo + guía. Configurable.
- [x] **A4 · ¿Se renombra «Profundidad» a «Enfoque»?** El panel controla la distancia de enfoque, no la profundidad de campo. *Recomendación: sí.* **Decidido (18/12/2026):** Sí: el panel pasa a llamarse «Enfoque».
- [x] **A5 · ¿Qué va en «Opción extra» del globo de ajustes de captura?** *Recomendación: en foto, el nivel No-Fusion (Sensor RAW, ProRAW o Procesada); en vídeo, el perfil de color (Rec. 709, HLG, Log, Log 2).* **Decidido (18/12/2026):** Es contextual: solo aparece con los formatos o códecs que la necesitan (p. ej. JPEG → compresión al 90 %), y puede haber más de una. Si hay varias, se recorren con un deslizador que sube y baja por la lista.
- [x] **A6 · ¿Qué controla el Camera Control (el botón lateral del iPhone 16 y posteriores)?** *Recomendación: zoom, EV, ISO y obturación, según el perfil.* **Decidido (18/12/2026):** Pulsar dispara. Deslizar sobre el sensor hace zoom. Si estás editando un parámetro, deslizar mueve el control seleccionado.
- [x] **A7 · Frecuencia de la red eléctrica por defecto: 50 Hz (Europa, gran parte de Latinoamérica) o 60 Hz (América del Norte, partes de Latinoamérica).** Define qué velocidades salen marcadas como seguras frente al parpadeo. *Recomendación: según la región del dispositivo, cambiable.* **Decidido (18/12/2026):** 50 Hz por omisión, configurable.
- [x] **A8 · ¿Una sola paleta de false color o varias?** Cada fabricante usa la suya. *Recomendación: una sola, documentada con leyenda (ver B4).* **Decidido (18/12/2026):** Una sola paleta, configurable.
- [x] **A9 · Commit de saneamiento.** El repositorio tiene un único commit y casi todo sin versionar. *Recomendación: hacer un commit ahora, antes de la fase F1.* (Un agente no hace commits sin que se lo pidas.) **Decidido (18/12/2026):** Hecho: commit `4629cff` (18/12/2026).

---

## B. Diseño en Pixelmator

> **Estado tras el diseño v2 (carpeta `Freyja Pantallas`, dic 2026).** Detalle en `FREYJA_SPEC.md` §2.5.
> - **B0:** lienzo nuevo de 2268 × 4914 px y casi sin iconos. Sigue pendiente **nombrar las capas** (hoy «Agrupar», «Trazado copia 8»).
> - **B3, B8 y la zebra:** los diseña Claude (pantalla de enfoque, HUD de grabación de Cinema, zebra y sus opciones con disposición nativa de iOS).
> - **B4:** decidido el estilo del histograma (canales en un solo gráfico, barras gruesas) y dónde viven las herramientas (paneles contextuales con icono de fijar).
> - **B6:** el selector de perfil es el segmentado Photo · Cinema · Press de Menu (nombres provisionales).
> - **B11:** la opción extra es contextual y puede haber varias (A5).

### B0. Reglas para cualquier documento nuevo (léelas una vez)

Estas reglas existen porque el generador (`Tools/design-import`) lee los .pxd y las pruebas miden la fidelidad del render contra lo que guarda Pixelmator.

- [ ] **Un documento por superficie**, como hasta ahora (`Cámara copia.pxd`, `CámaraMenú.pxd`, `Ajustes.pxd`). Dibújala **sobre una captura aplanada de la pantalla principal**, como en `CámaraMenú.pxd`, para que se vea en contexto.
- [ ] **Lienzo** de 720 × 1560 pt (o 1,4× como `CámaraMenú.pxd`, indicándolo), en sRGB. Si exportas en Display P3, avisa: el generador tiene que convertirlo.
- [ ] **Rejilla 21 × 21** (3 × 3 celdas de 7 × 7 módulos) sobre la superficie del panel. Todo elemento cae en módulos o en medios módulos. Puedes dejar una capa «rejilla» oculta como guía.
- [ ] **Nombres de capa descriptivos y estables** (por ejemplo «Waveform · traza», «Zebra · patrón»). El generador localiza las capas por su id y comprueba el nombre; si cambias un nombre, dilo.
- [ ] **Un grupo por estado**: reposo, pulsado, encendido (amarillo), deshabilitado/no disponible y, si aplica, alerta (rojo). Los estados que no dibujes los tendrá que inventar el código, y eso rompe la regla de seguir el diseño.
- [ ] **Colores del sistema de Freyja**: blanco apagado, amarillo `activeIconColor` encendido, rojo solo para la linterna y las alertas graves. **No uses un gris para «apagado»**: la regla de la app es que apagado es blanco. «No disponible» sí necesita un tratamiento propio, distinto de «apagado» (ver B10).
- [ ] **Tipografía**: SF Pro Display de anchura estándar. Cifras: usa las tabulares (todas del mismo ancho), para que los números que cambian no hagan bailar el texto.
- [ ] **Iconos**: SF Symbols (los convierte el generador). Anota el nombre del símbolo en el nombre de la capa.
- [ ] **Texto de ejemplo realista**: «1/48», «ISO 800», «5600 K», «00:12:04:18», no «Lorem». Ayuda a medir anchos y caídas de línea.
- [ ] **Una imagen de referencia por estado**: exporta un PNG por estado a `Design/` para que el agente compare.

---

### B1. Lectura de exposición y modos P/A/S/M

**Qué es.** La exposición es cuánta luz recibe el sensor. Se decide entre tres mandos: el **tiempo** que el obturador deja pasar la luz (obturación), el **tamaño del agujero** (apertura) y la **amplificación de la señal** (ISO). Si subes uno, para mantener el mismo brillo tienes que bajar otro: es el llamado «triángulo de exposición». Los modos son simplemente quién decide cada mando:

| Modo | Tú eliges | La cámara elige |
| --- | --- | --- |
| P (Programa) | Nada (solo compensación EV) | Tiempo, apertura e ISO |
| A (Prioridad a la apertura) | Apertura | Tiempo (e ISO si es automático) |
| S (Prioridad a la obturación) | Tiempo | Apertura/ISO |
| M (Manual) | Todo | Nada (salvo Auto ISO si lo activas) |

**Convención.** Una rueda física con las letras P/A/S/M encima de la cámara (Canon, Nikon, Sony). En el visor, una regla de −3 a +3 con una aguja: el **exposímetro**, que en M dice cuánto te alejas de la exposición que la cámara considera correcta.

**Subversión.** Fujifilm (X100, X-T) y Leica no tienen rueda de modos. Cada mando tiene una posición «A». Si pones la rueda de obturación en A y la apertura en un número, estás en prioridad a la apertura sin haber elegido ningún «modo»: el modo surge de los mandos. Es más humano, porque se piensa en «quiero este desenfoque» y no en «quiero el modo A».

**Propuesta para Freyja.** Ya tienes esa subversión construida: cada panel tiene su cápsula **Auto**. El modo resultante solo se **muestra**, no se elige. Hace falta diseñar:

- [ ] **Indicador de modo**: una letra (P, A, S o M) en un lugar fijo y discreto. ¿Junto a la lectura del zoom en la cúpula? ¿En la barra superior durante el ajuste? Elige un sitio y dibújalo en sus cuatro estados.
- [ ] **Exposímetro**: regla de −3 a +3 en tercios con su aguja, visible solo en S, M o cuando algo esté fijado. Recomendación: reutilizar la estética de la escala de los paneles (marcas finas, centro amarillo).
- [ ] **Aviso de límite**: cómo se ve «ISO al máximo, la foto saldrá oscura». Recomendación: la cifra del parámetro que llegó al límite parpadea una vez en amarillo (nunca rojo, que en Freyja es la linterna y lo grave).
- [ ] **Panel de ISO**: dos marcadores para los límites inferior y superior del Auto ISO sobre la misma escala (por ejemplo, dos corchetes). Es un control que casi ninguna app móvil resuelve bien.

---

### B2. Panel Apertura: física, fija o inexistente

**Qué es.** La apertura es el diámetro del agujero del objetivo. Se expresa con el número f (f/1.48, f/4): cuanto **más pequeño** el número, **más grande** el agujero, más luz y menos zona enfocada (fondo más desenfocado). El iPhone 18 Pro es el primero que la tiene **variable de verdad** (f/1.48 a f/4, solo en la cámara principal); en el resto de cámaras y lentes es fija.

**Convención.** Un anillo en el objetivo con clics en cada tercio de paso. En las cámaras con objetivo de apertura fija (compactas) el control directamente no aparece.

**Subversión.** Las apps de móvil suelen mostrar un «f/1.4–f/16» falso que en realidad es un desenfoque calculado (modo Retrato). Freyja decide **no mentir**: la apertura es física o no existe.

**Para el .pxd:**

- [ ] **Estado «variable»**: escala con los cuatro valores reales (f/1.48, f/1.8, f/2.8, f/4), sin marcas intermedias inventadas.
- [ ] **Estado «fija»**: el valor (por ejemplo «f/2.2») grande y sin escala, con una línea de texto «Apertura fija en esta lente». Es el caso de casi todos los iPhone.
- [ ] **Cápsulas**: Auto y las referencias.
- [ ] **Opcional**: si algún día quieres el desenfoque calculado, irá en otro lugar y con otro nombre («Desenfoque de fondo»), nunca en este panel.

---

### B3. Panel Enfoque (hoy «Profundidad»)

**Qué es.** Enfocar es mover un grupo de lentes para que el plano nítido caiga sobre el sujeto. **AF-S**: la cámara enfoca una vez y se queda ahí. **AF-C**: sigue enfocando mientras el sujeto se mueve. **MF**: enfocas tú.

**Convención.** Un anillo de enfoque con una escala en metros y pies. En cine, un **follow focus**: una rueda lateral con un disco blanco donde el foquista apunta a lápiz las marcas («A» la actriz, «B» la puerta).

**Subversión.** El iPhone no sabe en metros dónde está enfocado: solo conoce una posición de 0 a 1 del motor. Las apps fingen metros. Freyja muestra la verdad: la posición, y los metros solo como «≈» si se han calibrado. Además, la subversión más bonita del cine viene del propio follow focus: **las marcas son del usuario**, no del fabricante.

**Para el .pxd:**

- [ ] **Escala de posición** (cerca ↔ lejos, sin metros) con el símbolo de la flor (macro) a un lado y el de la montaña (∞) al otro, la convención universal.
- [ ] **Marcas del usuario**: A, B, C… sobre la escala, como el disco del foquista. Estado con marca puesta y estado vacío.
- [ ] **Estado calibrado**: la misma escala con «≈ 1,5 m».
- [ ] **AF-S / AF-C / MF** como cápsulas (ya existen) y el candado como AF Lock (ya existe).

---

### B4. Monitorización: histograma, waveform, false color, zebra y clipping

Es la superficie que más falta. Todas estas herramientas responden a la pregunta «¿está bien expuesto?», cada una a su manera.

| Herramienta | Qué enseña | Cómo se lee |
| --- | --- | --- |
| **Histograma** | Cuántos píxeles hay de cada brillo. | Izquierda = sombras, derecha = luces. Una montaña pegada al borde derecho significa luces quemadas. |
| **Waveform** | El brillo de cada columna de la imagen. | El eje horizontal es la imagen de izquierda a derecha; el vertical es el brillo, de 0 a 100 IRE (IRE es la unidad de brillo de vídeo: 0 es negro y 100 es el blanco máximo). Se ve dónde está la cara y a qué nivel. |
| **Vectorscopio** | El color: hacia dónde tira y con cuánta saturación. | Un círculo con las marcas R, Y, G, C, B, M y una línea diagonal (la «línea de piel»), donde caen los tonos de piel de cualquier etnia. |
| **False color** | Colorea la imagen por niveles de brillo. | Una leyenda: violeta = negro recortado, azul = casi negro, verde = gris medio, rosa = piel bien expuesta, amarillo = cerca del máximo, rojo = quemado (paleta de ARRI; cada marca tiene la suya). |
| **Zebra** | Rayas diagonales sobre las zonas que pasan de un umbral. | A 100 %: lo que se quema. A 70 %: guía de la piel clara. |
| **Clipping** | Marca lo recortado por arriba y por abajo. | Normalmente parpadeo o un color plano. |

**Convención.** En los monitores de cine (Atomos, SmallHD) y en la app Blackmagic Camera, las herramientas se superponen en una esquina, semitransparentes y pequeñas, y se activan con un botón por herramienta. En las cámaras de fotos, el histograma va en una esquina del visor.

**Subversión.** Halide reduce el histograma a una tira mínima y lo enciende solo mientras tocas la exposición: **la herramienta aparece cuando la necesitas y desaparece después**. Encaja con la sobriedad de Freyja y con su escala de zoom, que ya sube al tocar y baja sola.

**Propuesta para Freyja.** Dos ideas a elegir (o dibuja las dos y decide al verlas):

1. **Contextual**: al abrir el panel de un parámetro de exposición (obturación, ISO, EV, apertura), un histograma fino aparece sobre la toma, pegado al panel. Se va al cerrarlo.
2. **Permanente opcional**: un interruptor nuevo en la hoja (o un ciclo en un icono de la barra superior, como la cuadrícula: nada → histograma → waveform → false color → zebra) que deja la herramienta fija en una esquina.

Lo que debe contener el .pxd:

- [ ] Histograma de luminancia y en RGB (tres curvas superpuestas), tamaño compacto y tamaño ampliado.
- [ ] Waveform con sus líneas de referencia (0, 50 y 100 IRE) y su versión «parade» (R, G y B lado a lado).
- [ ] Vectorscopio con la retícula y la línea de piel.
- [ ] False color: la imagen de ejemplo coloreada **y su leyenda** (sin leyenda nadie la entiende).
- [ ] Zebra: el patrón de rayas (ángulo, grosor, opacidad) y el selector de umbral (70, 90, 100 %).
- [ ] Clipping: cómo se marcan las luces y los negros recortados.
- [ ] Dónde vive cada herramienta y cómo se enciende (idea 1 o 2).
- [ ] Una etiqueta pequeña que diga qué se mide: «vista previa» o «RAW». Es una distinción técnica importante: la vista previa está procesada.

---

### B5. Ayudas de enfoque: peaking y magnificación

**Qué es.** El **peaking** pinta de color los bordes que están nítidos: donde aparece el color, ahí está el foco. La **magnificación** amplía un trozo de la imagen (2×, 4×, 8×) solo en pantalla, para enfocar con precisión. No es zoom: lo que se graba no cambia.

**Convención.** Peaking en rojo (Sony) o verde (Blackmagic), con intensidad baja, media o alta. Magnificación con un botón: muestra un recuadro con «5×» y se mueve con el dedo.

**Subversión.** Halide amplía **automáticamente** mientras giras el enfoque manual y vuelve a la imagen completa al soltar. Cero botones: la ayuda aparece con el gesto que la necesita.

**Para el .pxd:**

- [ ] Peaking sobre la imagen de ejemplo en los cuatro colores (rojo, verde, azul y blanco).
- [ ] El sitio donde se elige el color y la intensidad (¿cápsulas en el panel Enfoque?).
- [ ] Magnificación: el estado ampliado, el indicador «4×» y la marca de dónde está el recuadro dentro de la imagen completa (un minimapa).
- [ ] Decidir si la magnificación es automática al mover la escala de enfoque (recomendado) o con botón.

---

### B6. Perfiles PHOTO, CINEMA y PRESS

**Qué es.** Un perfil es la cámara preparada para un oficio. En foto importan el diafragma y el tiempo; en cine, los fps y el ángulo de obturación; en prensa, la rapidez y los metadatos. Cambiar de perfil cambia qué está a mano.

**Convención.** Las posiciones C1, C2 y C3 de la rueda de modos (Canon, Sony) guardan configuraciones completas. Las cámaras de cine ni lo plantean: son de cine.

**Subversión.** En vez de que el perfil sea un «modo», que **reordene los mismos nueve huecos de la hoja de ajustes**. La hoja 3 × 3 no cambia de aspecto, solo de contenido: en CINEMA, el hueco de Apertura (inútil en casi todos los iPhone) pasa a ser FPS. Respeta el diseño y reduce controles.

**Para el .pxd:**

- [ ] **Selector de perfil**. Dónde: ¿una pulsación larga en la píldora Foto/Vídeo? ¿Una cuarta posición en la píldora? ¿Una fila en el globo de ajustes de captura? Dibuja al menos dos opciones.
- [ ] **Las tres hojas 3 × 3**, una por perfil, con sus nueve opciones. Propuesta:

| Hueco | PHOTO | CINEMA | PRESS |
| --- | --- | --- | --- |
| 1 | Obturación | FPS | Obturación |
| 2 | Balance de blancos | Ángulo | ISO |
| 3 | ISO | ISO | Enfoque |
| 4 | Enfoque | Balance de blancos | Ráfaga |
| 5 | Tinte | Enfoque | Compensación |
| 6 | Compensación | LUT | Metadatos |
| 7 | Apertura | Audio | Ubicación |
| 8 | Macro | Estabilización | RAW + JPEG |
| 9 | Nivel | Almacenamiento | Nivel |

- [ ] **Indicador de perfil activo**, discreto y siempre visible (una palabra pequeña, «CINE», en algún borde).
- [ ] **Los glifos nuevos** (FPS, LUT, audio, estabilización, almacenamiento, ráfaga, metadatos) escogidos entre los SF Symbols.

---

### B7. Panel FPS y ángulo de obturación (CINEMA)

**Qué es.** Los **fps** son los fotogramas por segundo: 24 es el cine, 25 la televisión europea, 30 la americana, 60/120 la cámara lenta. El **ángulo de obturación** expresa el tiempo de exposición respecto a los fps: 180° = medio fotograma (a 24 fps, 1/48 s), que es el desenfoque de movimiento «natural» del cine. A 360° el movimiento se emborrona más; a 45° se vuelve seco y nervioso (las batallas de *Salvar al soldado Ryan*).

**Convención.** Las cámaras de cine (ARRI, RED) muestran **ángulo**; las de foto que graban vídeo muestran **velocidad**. Off-speed: grabar a 120 fps para reproducir a 24 (cámara lenta 5×).

**Subversión.** El panel de obturación de Freyja ya permite cambiar entre velocidad y ángulo sin alterar la exposición. Llévalo más lejos: marca en la escala **los valores seguros frente al parpadeo** de la red eléctrica (172,8° a 24 fps en Europa) con un punto, igual que ya se marca el valor de partida.

**Para el .pxd:**

- [ ] Panel FPS: escala con 23,976, 24, 25, 29,97, 30, 48, 50, 60, 120 y la cápsula «Off-speed» con su velocidad de reproducción.
- [ ] En el panel de obturación: el punto de «seguro a 50/60 Hz».
- [ ] Cómo se ve un valor que no permite la cámara actual (ver B10).

---

### B8. Pantalla de grabación de cine (HUD)

**Qué es.** Mientras se graba hay que saber: que se está grabando, cuánto tiempo va (en **timecode**: horas:minutos:segundos:fotogramas), cuánto queda en el disco, la temperatura, si se pierden fotogramas y si el audio entra bien.

**Convención.** Un punto rojo o el borde rojo de la pantalla (el «tally», la luz roja de las cámaras de estudio). El timecode arriba al centro. El tiempo restante y la batería en una esquina. Los medidores de audio como dos barras verticales verde-amarillo-rojo.

**Subversión.** Blackmagic Camera pone toda la información en una barra superior densa. En Freyja, la barra superior tiene iconos que no sirven mientras se graba (filtro, proporción): **la barra superior se transforma en el HUD al grabar** y vuelve a ser la barra de iconos al parar. Mismo espacio, mismo cristal, otro contenido.

**Para el .pxd:**

- [ ] La barra superior en modo grabación: timecode, tiempo restante, temperatura y fotogramas perdidos.
- [ ] El indicador de grabación (¿punto rojo? ¿halo rojo en el botón de grabar?). Ojo: el rojo ya es de la linterna. Decide si la grabación comparte el rojo (es una alerta) o no.
- [ ] Los medidores de audio (dónde y en qué tamaño).
- [ ] Los estados de alerta: disco casi lleno, temperatura alta y fotogramas perdidos, cada uno con su icono.
- [ ] El contador actual de grabación encima de la barra inferior: ¿se queda o lo sustituye el timecode?

---

### B9. Formulario de metadatos (PRESS)

**Qué es.** En prensa, cada foto viaja con su ficha: autor, pie de foto, titular, lugar, evento, crédito y copyright. La norma es IPTC. Sin ficha, una agencia no puede publicar la foto.

**Convención.** Photo Mechanic, el estándar del oficio, usa **plantillas** que se rellenan antes del evento (autor, copyright, evento, lugar) y se aplican solas a cada foto. Después solo se escribe el pie de cada imagen.

**Subversión.** Dictado: el pie se dice en voz alta justo después de disparar, mientras la escena está fresca, y se transcribe. Es lo que hacen a mano los reporteros con grabadoras.

**Propuesta.** El formulario no tiene que seguir la estética del .pxd (es texto, no cámara). Recomendación: una hoja nativa de iOS con lista agrupada. Solo diseñas:

- [ ] Cómo se entra al formulario desde la hoja PRESS (el hueco «Metadatos»).
- [ ] Un indicador pequeño de «plantilla activa: Evento X».
- [ ] Opcional: el botón de dictado del pie tras el disparo.

---

### B10. Estados «no disponible» y avisos

**Qué es.** Freyja enseña solo lo que el teléfono puede hacer. Pero la hoja 3 × 3 no puede tener huecos vacíos, así que una opción debe poder verse como **no disponible en esta cámara** (por ejemplo, Apertura en un iPhone 15).

**Convención.** Gris atenuado. **Pero Freyja prohíbe atenuar para «apagado»**: por eso hay que diseñar un tercer estado que se distinga de apagado (blanco) y encendido (amarillo).

**Ideas:** glifo blanco con una barra diagonal fina; glifo con un candado pequeño; círculo de la opción sin relleno. Elige una.

- [ ] Estado «no disponible» de una opción de la hoja.
- [ ] Estado «no disponible» de una cápsula de panel (por ejemplo, Bulb en vídeo).
- [ ] Un aviso breve («Necesita iPhone 18 Pro»): dónde aparece y cuánto dura.

---

### B11. Globo de ajustes de captura: contenido de las filas

**Qué es.** El globo ya está diseñado; solo hay que definir el texto de cada menú, que ahora cambia según Foto o Vídeo.

- [ ] Ver la tabla de `FREYJA_SPEC.md` §9.5 y confirmar los nombres que verá el usuario. Sugerencia de nombres humanos para los niveles No-Fusion: «Sensor (RAW puro)», «ProRAW (Apple)», «Procesada».
- [ ] Decidir dónde van la resolución (12/24/48 MP) y los fps si «Opción extra» se usa para otra cosa (¿una cuarta fila? Eso sí cambia el diseño: dibújala).
- [ ] Estado del globo en modo Vídeo (la compresión pasa a ser bitrate, desactivada con ProRes).

---

### B12. Focus pull (tirar de foco)

**Qué es.** Pasar el foco de un sujeto a otro durante la toma, con un ritmo controlado. Es lo que hace el foquista.

**Convención.** En móvil (Filmic Pro, Blackmagic Camera): dos marcas A y B en un deslizador y un botón que las recorre en un tiempo dado.

**Subversión.** Que la transición tenga **curva**, como un foquista humano que arranca suave y frena al llegar. Freyja ya tiene curvas de movimiento (`MotionCurve`): se reutilizan como curvas de enfoque.

**Para el .pxd:**

- [ ] Las marcas A, B, C en la escala del panel Enfoque (ver B3).
- [ ] El control de duración y de curva (¿cápsulas «Suave», «Lineal», «Seco»?).
- [ ] El botón que ejecuta el recorrido y su estado en curso (barra de progreso sobre la escala).

---

### B13. Exposición larga, horquillado, temporizador e intervalómetro

**Qué es.** **Exposición larga**: dejar el obturador abierto segundos para que el agua se vuelva seda o las luces de los coches, estelas. El iPhone no puede hacerlo de verdad: Freyja lo simula sumando muchas fotos («Bulb por acumulación»). **Horquillado** (*bracketing*): varias fotos seguidas con distinta exposición o enfoque, para elegir o combinar después. **Intervalómetro**: una foto cada X segundos (time-lapse).

**Convención.** Una cuenta atrás en grande; en el intervalómetro, «12/300».

**Subversión.** Mostrar en vivo **cómo se va formando la imagen acumulada**, como un revelado en la cubeta. Es honesto (el usuario ve que es computacional) y bello.

**Para el .pxd:**

- [ ] Cuenta atrás del temporizador (sobre el obturador, que ya se oscurece al pulsar).
- [ ] Progreso de la acumulación con el rótulo «Bulb (acumulación)».
- [ ] Contador de horquillado e intervalómetro.
- [ ] Dónde se configuran (¿cápsulas del panel de obturación? ¿Una opción de la hoja en PHOTO?).

---

### B14. Revisión después del disparo (PRESS y RAW)

**Qué es.** Tras disparar, el profesional mira la foto ampliada, el histograma **del archivo real** y, en prensa, si la ficha y la integridad están bien.

**Convención.** El botón de reproducción de la cámara, con la información superpuesta.

**Para el .pxd:**

- [ ] Vista de revisión con el histograma del archivo, el formato (DNG, HEIF) y un sello de integridad («SHA-256 verificado»).
- [ ] Entrada desde la galería (el botón redondo de la barra inferior).

---

## C. Trabajo técnico por fases

Lo puede ejecutar un agente siguiendo `FREYJA_SPEC.md`. Al lado va lo que necesita de ti.

### F0 · Saneamiento y capacidades
- [ ] Commit de saneamiento (tú: A9).
- [ ] Módulo `CameraKit/Capabilities`: instantánea de capacidades y volcado a JSON.
- [ ] Ejecutarlo en tus iPhone y guardar los JSON en `Design/` o en las pruebas (tú: conectar los teléfonos).
- [ ] Sustituir las listas fijas de ISO, enfoque y balance de blancos por rangos del dispositivo.
- [ ] Elegir el dispositivo físico o virtual según el modo y fijar `activeFormat`.

### F1 · Foto manual y No-Fusion (necesita: A4, A5, B1, B2, B3, B10, B11)
- [ ] Conectar los paneles a la cámara: ISO, obturación, EV, balance de blancos, tinte, enfoque y apertura física.
- [ ] Modos P/A/S/M deducidos de las cápsulas Auto y Auto ISO con límites.
- [ ] Sensor RAW, ProRAW y Procesada; RAW + HEIF/JPEG; resolución 12/24/48 MP.
- [ ] Original intacto: el filtro solo afecta a la Procesada.
- [ ] Temporizador y ráfaga.

### F2 · Monitorización (necesita: A8, B4, B5)
- [ ] Módulo `Monitoring` con ruta de vista propia.
- [ ] Histograma, zebra, clipping, false color, peaking, magnificación y waveform.
- [ ] LUT `.cube` de visualización.

### F3 · Cine (necesita: A3, A7, B6, B7, B8)
- [ ] Módulo `CinemaCapture`: grabar desde la ruta de cine, no desde la vista previa.
- [ ] Formatos, fps, HEVC 10 bit, ProRes, Apple Log y Log 2.
- [ ] Ángulo de obturación con valores antiparpadeo, bloqueo de lente y estabilización.
- [ ] Audio PCM y medidores; fotogramas perdidos; temperatura.

### F4 · Almacenamiento profesional (necesita: A2, B8)
- [ ] SSD externo, estimación de espacio y duración, prueba de escritura.
- [ ] ProRes RAW, proxies, timecode y genlock.

### F5 · Enfoque avanzado (necesita: B3, B12)
- [ ] Focus pull con marcas y curvas, seguimiento de sujetos y escala con calibración.

### F6 · Captura avanzada (necesita: B13)
- [ ] Horquillados, intervalómetro, focus bracketing, Bulb por acumulación y panorámica.

### F7 · PRESS e integridad (necesita: A2, B6, B9, B14)
- [ ] IPTC/XMP, sidecars, SHA-256 y registro encadenado.
- [ ] Perfiles con su hoja 3 × 3; plantillas de metadatos; lectura de Apple Reference Image.

### F8 · Exportación y botones físicos (necesita: A1, A6)
- [ ] JPEG XL, OpenEXR, TIFF 32/BigTIFF, AVIF, WebP y PNG/APNG.
- [ ] FFV1/MKV y WebM (offline).
- [ ] Camera Control, botones de volumen y disparador remoto.

---

## D. Orden recomendado

1. **Hoy:** A1–A9 (decisiones, un rato).
2. **Diseño, primera tanda (desbloquea F1):** B1, B2, B3, B10, B11.
3. **Mientras un agente hace F0–F1:** diseño de B4 y B5 (desbloquea F2).
4. **Después:** B6, B7, B8 (cine) → F3–F4.
5. **Al final:** B9, B12, B13, B14 → F5–F7; F8 cuando todo lo anterior esté estable.

Cuando termines un diseño, deja el .pxd en `Design/` y pide «genera los tokens de B_ e implementa la fase F_». El agente leerá esta guía, el spec y el .pxd.

---

## E. Glosario mínimo

| Término | En una frase |
| --- | --- |
| EV | Un «paso» de luz: +1 EV es el doble de luz y −1 EV la mitad. |
| Tercio de paso | La división fina habitual de los mandos: tres clics por EV. |
| IRE | Unidad de brillo de vídeo: 0 es negro y 100 es el blanco máximo. |
| RAW | Los datos del sensor casi sin procesar; se revelan después, como un negativo. |
| ProRAW | El RAW de Apple, que ya mezcla varias fotos (fusión). |
| No-Fusion | Captura sin mezclar varias fotos: lo que vio el sensor en un instante. |
| Log | Grabación «plana» y gris que guarda más rango de luces y sombras para corregir el color después. |
| LUT | Una tabla que transforma colores; en Freyja sirve para ver el Log «bonito» sin cambiar el archivo. |
| Timecode | El reloj de cada fotograma, para sincronizar cámaras y sonido. |
| Genlock | Sincronizar el disparo de varias cámaras a una señal común. |
| Proxy | Una copia ligera del vídeo para montar rápido; el original pesado queda aparte. |
| Sidecar | Archivo pequeño (.xmp) que acompaña a la foto con sus metadatos. |
| SHA-256 | La huella del archivo: si cambia un solo bit, cambia la huella. |
