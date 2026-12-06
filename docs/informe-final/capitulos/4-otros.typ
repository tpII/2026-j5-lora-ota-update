#import "../utils/report_helpers.typ": *

= Otra documentación relacionada <sec-documentacion>

== Fotos de las partes construidas <sec-fotos>

Cada nodo es una placa Heltec con su antena, sin partes construidas aparte (@sec-hardware). La @fig-linea-oled muestra un nodo V4.3 durante la prueba de mallas de noviembre (@sec-mediciones-actualizacion). En el OLED, la primera fila indica el identificador del nodo, el modelo de placa, la modulación y la potencia, y las siguientes son las últimas líneas de la VM.

#figure(
  caption: [Nodo `D6D8`, una Heltec WiFi LoRa 32 V4.3 con su antena, con el texto de depuración en el OLED.],
  image("../fotos/line_test_node_display.jpg", width: 55%),
) <fig-linea-oled>

Las dos fotos siguientes son de la prueba de comunicación de octubre (@sec-campo).

#grid(
  columns: (1fr, 1fr),
  column-gutter: 1.2em,
  align: top,
  figure(
    caption: [Fotografía de una Heltec WiFi LoRa 32 V4.3 desde la avenida 1.],
    image("../fotos/72-1.jpg", height: 8cm),
  ),
  figure(
    caption: [Fotografía de una Heltec WiFi LoRa 32 V2 desde la calle 4.],
    image("../fotos/72-4.jpeg", height: 8cm),
  ),
)

== Capturas del panel de control <sec-capturas>

Las capturas corresponden al panel de la @sec-panel con nodos simulados, por lo que los identificadores y los valores que se ven no son de una sesión con placas.

#let captura(nombre, titulo, ancho: 100%) = figure(
  caption: titulo,
  image("../screenshots/" + nombre + ".png", width: ancho),
)

#captura(
  "00-top",
  [Nodos conectados, uno por USB y otro por WiFi, y grafo de conexiones. Los nodos que no tienen consola se conocen por sus #msg("HELLO") o por sus respuestas de estado.],
)

#grid(
  columns: (1fr, 1fr),
  column-gutter: 1em,
  align: top,
  captura(
    "tab-network",
    [Pestaña Red: parámetros de radio, estado de la red con la ruta de cada nodo, vecinos y eco.],
  ),
  captura(
    "tab-program",
    [Pestaña Programa: editor, intérprete de referencia y estado de la VM del nodo (M5).],
  ),
)

#grid(
  columns: (1fr, 1fr),
  column-gutter: 1em,
  align: top,
  captura(
    "tab-update",
    [Pestaña Actualización: clave del operador, firma y carga, activación, estado de cada nodo y métricas. Corresponde al caso de uso de la @sec-caso-de-uso.],
  ),
  captura(
    "tab-measurements",
    [Pestaña Mediciones: barrido de potencia, prueba de capacidad, prueba de comunicación y exportación.],
  ),
)

#grid(
  columns: (1fr, 1fr),
  column-gutter: 1em,
  align: top,
  captura(
    "tab-events",
    [Pestaña Flujo de eventos: las líneas de la consola de todos los nodos y el envío de comandos.],
  ),
  captura(
    "02-mobile",
    [El panel en la pantalla de un celular.],
    ancho: 55%,
  ),
)

== Videos <sec-video>

Hay un par de videos correspondientes a las pruebas con mallas.
- En #link("https://jms.ar/tdp2-mallas-1") se muestra el estado de la conexión entre cuatro nodos en línea.
- En #link("https://jms.ar/tdp2-mallas-2") se muestra la distribución y la activación de un programa en la malla.

== Enlaces <sec-enlaces>

- *Repositorio de código fuente*: #link("https://github.com/tpII/2026-j5-lora-ota-update"), con el firmware, el panel, los contratos y las ADR.
- *Bitácora*: #link("https://jms.ar/tdp2-bitacora")
- *Panel de control publicado*: #link("https://j5-lora-ota.finisterre.app")
