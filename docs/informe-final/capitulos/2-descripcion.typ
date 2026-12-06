#import "../utils/report_helpers.typ": *

= Presentación esquemática del proyecto <sec-esquema>

== Procesos y funciones <sec-procesos>

La @fig-esquema muestra las partes del sistema y cómo se comunican. La computadora del operador ejecuta el panel de control en un navegador y llega a un nodo por el puerto serie USB o por el punto de acceso WiFi de ese nodo. Los nodos se comunican entre sí únicamente por LoRa, y todos cumplen las mismas funciones.

#figure(
  caption: [Esquema del sistema. El panel de control se conecta a cualquier nodo; los nodos B, C y D representan al resto de la red.],
  {
    set text(size: 7.5pt)
    set par(justify: false)
    let ancho = 2.9cm
    let parte(color, body) = rect(
      fill: color.fill,
      stroke: 0.5pt + color.stroke,
      inset: 3pt,
      radius: 2pt,
      width: 100%,
      align(center, body),
    )
    let titulo(nombre, detalle) = stack(
      dir: ttb,
      spacing: 2pt,
      align(center, text(weight: "bold", size: 8.5pt, nombre)),
      align(center, text(size: 6.5pt, fill: luma(80), detalle)),
    )
    let nodo(nombre, modelo) = box(width: ancho, stack(
      dir: ttb,
      spacing: 3pt,
      titulo(nombre, modelo),
      parte(col-radio)[Radio LoRa: trama con HMAC],
      parte(col-mcu)[Presencia · Pedido de estado · Eco · Corridas],
      parte(col-mcu)[Transferencia y activación de imágenes],
      parte(col-mcu)[Micro VM],
      parte(col-usb)[Consola: serie USB y WebSocket sobre WiFi],
      parte(col-oled)[OLED de depuración],
    ))
    let pc = box(width: ancho, stack(
      dir: ttb,
      spacing: 3pt,
      titulo([Computadora del operador], [Navegador basado en Chromium]),
      parte(col-panel)[Panel de control (PWA)],
      parte(col-panel)[Grafo de conexiones · Radio · Flujo de eventos],
      parte(col-panel)[Ensamblador · Intérprete de referencia],
      parte(col-panel)[Firma, carga y activación de imágenes],
      parte(col-panel)[Mediciones y exportación],
    ))
    let caja = (fill: rgb("#fbfbfc"), stroke: 0.8pt + rgb("#4b4b57"))
    let lora = (stroke: 1pt + col-radio.stroke)
    let et(color, body) = text(size: 6.5pt, fill: color, body)
    diagram(
      spacing: (1.4cm, 0.9cm),
      node-shape: rect,
      node-corner-radius: 4pt,
      node-inset: 5pt,
      label-sep: 2pt,
      node((0, 1), pc, name: <pc>, ..caja),
      node((1, 1), nodo([Nodo A], [Heltec V2 o V4.3]), name: <a>, ..caja),
      node((2, 1), nodo([Nodo B], [Heltec V2 o V4.3]), name: <b>, ..caja),
      node((3, 1), nodo([Nodo C], [Heltec V2 o V4.3]), name: <c>, ..caja),
      node((2, 2), nodo([Nodo D], [Heltec V2 o V4.3]), name: <d>, ..caja),
      edge(<pc>, <a>, "<->", et(bus-usb)[USB o\ WiFi], stroke: 0.9pt + bus-usb),
      edge(<a>, <b>, "<->", et(col-radio.stroke)[LoRa], ..lora),
      edge(<b>, <c>, "<->", et(col-radio.stroke)[LoRa], ..lora),
      edge(<b>, <d>, "<->", et(col-radio.stroke)[LoRa], ..lora),
      edge(<c>, <d>, "<->", et(col-radio.stroke)[LoRa], ..lora),
    )
  },
) <fig-esquema>

La @fig-funciones abre esas partes en sus funciones y distingue las que implementó el grupo de las que provienen de otras fuentes. En el firmware son de terceros el core de Arduino para ESP32 @espressif_core y las bibliotecas RadioLib @radiolib, ArduinoJson @arduinojson y U8g2 @u8g2; en el panel, las bibliotecas de interfaz y las API del navegador. El protocolo completo, desde la trama hasta la transferencia y la activación, la micro VM y las herramientas de medición son del grupo. Los valores del protocolo que comparten el firmware y el panel se escriben una sola vez, en un contrato del que se generan las fuentes de ambos.

#figure(
  kind: image,
  caption: [Procesos y funciones del firmware y del panel de control, de la aplicación (arriba) al hardware (abajo).],
  {
    set text(size: 7.5pt)
    set par(justify: false, leading: 0.5em)
    let bloque(color, titulo, detalle: none, punteado: false) = rect(
      fill: color.fill,
      stroke: (paint: color.stroke, thickness: 0.5pt, dash: if punteado { "dashed" } else { "solid" }),
      inset: 4pt,
      radius: 2pt,
      width: 100%,
      align(center + horizon, {
        strong(titulo)
        if detalle != none {
          linebreak()
          text(size: 6.5pt, detalle)
        }
      }),
    )
    let fila(..bloques) = grid(
      columns: bloques.pos().len() * (1fr,),
      column-gutter: 3pt,
      ..bloques.pos()
    )
    let pila(titulo, ..filas) = stack(
      dir: ttb,
      spacing: 3pt,
      align(center, text(weight: "bold", size: 9pt, titulo)),
      v(2pt),
      ..filas.pos(),
    )
    grid(
      columns: (1fr, 1fr),
      column-gutter: 12pt,
      row-gutter: 6pt,
      pila(
        [Firmware del nodo],
        bloque(col-propio, [Aplicación], detalle: [Bucle principal y comandos de consola]),
        fila(
          bloque(col-propio, [Presencia], detalle: [#msg("HELLO") y vecinos]),
          bloque(col-propio, [Pedido de estado], detalle: [Ruta y retransmisión]),
          bloque(col-propio, [Eco y corridas], detalle: [Mediciones de radio]),
        ),
        fila(
          bloque(col-propio, [Transferencia], detalle: [Ráfagas y reportes]),
          bloque(col-propio, [Activación], detalle: [Versión activa]),
          bloque(col-propio, [Micro VM], detalle: [Programa y GPIO]),
        ),
        fila(
          bloque(col-propio, [Imagen], detalle: [Formato, firma y programa]),
          bloque(col-propio, [Red], detalle: [Trama con HMAC, repetidos y cola de transmisión]),
        ),
        fila(
          bloque(col-propio, [Radio]),
          bloque(col-propio, [Consola]),
          bloque(col-propio, [OLED]),
          bloque(col-propio, [Placa]),
        ),
        fila(
          bloque(col-terceros, [RadioLib]),
          bloque(col-terceros, [ArduinoJson]),
          bloque(col-terceros, [U8g2]),
          bloque(col-terceros, [libsodium]),
        ),
        bloque(
          col-terceros,
          [Core de Arduino para ESP32],
          detalle: [WiFi, servidor HTTP con WebSocket, NVS, SPI, I2C y GPIO],
        ),
        bloque(
          col-plataforma,
          [Placa Heltec WiFi LoRa 32],
          detalle: [ESP32 o ESP32-S3, SX1276 o SX1262, OLED y USB],
          punteado: true,
        ),
      ),
      pila(
        [Panel de control],
        bloque(
          col-propio,
          [Interfaz],
          detalle: [Red, Programa, Actualización, Mediciones y Flujo de eventos],
        ),
        fila(
          bloque(col-propio, [Estado de cada nodo], detalle: [Derivado de sus eventos]),
          bloque(col-propio, [Grafo de conexiones], detalle: [Vecinos y respuestas de estado]),
        ),
        fila(
          bloque(col-propio, [Actualización], detalle: [Carga, activación y M1 a M3]),
          bloque(col-propio, [VM], detalle: [Ensamblador e intérprete]),
          bloque(col-propio, [Mediciones], detalle: [Pruebas y exportación]),
        ),
        fila(
          bloque(col-propio, [Imagen], detalle: [Formato y firma]),
          bloque(col-propio, [Consola], detalle: [Eventos y comandos]),
          bloque(col-propio, [Transportes], detalle: [Serie y WebSocket]),
        ),
        bloque(col-terceros, [Svelte PWA]),
        bloque(
          col-plataforma,
          [Navegador basado en Chromium],
          detalle: [Web Serial, WebSocket, Web Crypto y File System Access],
          punteado: true,
        ),
      ),
      grid.cell(colspan: 2, bloque(
        col-propio,
        [Contrato del protocolo],
        detalle: [Tamaños, códigos, rangos, plazos, comandos y eventos, de los que se generan las fuentes del firmware y del panel],
      )),
      grid.cell(colspan: 2, align(center, {
        let muestra(color, punteado: false) = box(
          width: 9pt,
          height: 6pt,
          fill: color.fill,
          stroke: (paint: color.stroke, thickness: 0.5pt, dash: if punteado { "dashed" } else { "solid" }),
          baseline: 0pt,
        )
        [#muestra(col-propio) Implementado por el grupo #h(1em) #muestra(col-terceros) Bibliotecas de terceros #h(1em) #muestra(col-plataforma, punteado: true) Hardware y plataforma]
      })),
    )
  },
) <fig-funciones>

Sobre esas funciones se apoyan los casos de uso del operador, todos desde el panel:

+ *Observar la red.* El grafo de conexiones muestra cada nodo con su versión activa, su versión disponible, el estado de su VM y la calidad de cada enlace. De los vecinos del nodo conectado, el panel se entera por sus #msg("HELLO")\; de los demás, por el pedido de estado, cuya respuesta trae la ruta por la que volvió.
+ *Escribir y probar un programa.* El panel ensambla el programa y lo ejecuta en su intérprete de referencia antes de enviarlo a la red.
+ *Actualizar la red.* El operador firma el programa como imagen, la carga en un nodo, espera a que todos los nodos la tengan disponible y ordena la activación. La secuencia de mensajes está en la @sec-protocolo y el caso de uso completo, en la @sec-caso-de-uso.
+ *Revertir.* El panel pide el programa activo a un nodo, o toma uno que ya firmó, y lo vuelve a firmar con una versión nueva.
+ *Medir el enlace.* Ecos con un vecino, corridas de paquetes de prueba, barrido de potencia, prueba de capacidad y prueba de comunicación en campo.
+ *Exportar.* Cada medición y cada actualización se guardan en una carpeta con su ficha, todos los eventos y un resumen.

Las dos partes centrales del sistema son el protocolo con que los nodos se comunican por LoRa, que se detalla en la @sec-protocolo, y la micro VM que ejecuta los programas, en la @sec-vm.

#pagebreak()
=== Protocolo de la red <sec-protocolo>

El protocolo es propio del proyecto y es lo único que viaja por LoRa. Con ocho tipos de mensaje resuelve tres funciones. La presencia permite que cada nodo conozca a sus vecinos, la actualización distribuye una imagen a todos los nodos y la activa, y el pedido de estado le da al panel el estado de los nodos que el nodo conectado no escucha. A ellas se suman los mensajes con que se mide el enlace. Esta sección resume las reglas, que están completas y campo por campo en la carpeta ```txt docs/protocol/``` del repositorio (@sec-enlaces).

==== Trama y mensajes
#let campos(..celdas) = {
  set text(size: 7.5pt)
  set par(justify: false, leading: 0.45em)
  table(
    columns: celdas.pos().map(celda => celda.ancho),
    align: center + horizon,
    inset: (x: 5pt, y: 4pt),
    stroke: 0.5pt + luma(90),
    ..celdas
      .pos()
      .map(celda => table.cell(fill: celda.color.fill)[#strong(celda.nombre)\ #text(size: 6.5pt, celda.bytes)]),
  )
}
#let campo(nombre, bytes, color, ancho: auto) = (nombre: nombre, bytes: bytes, color: color, ancho: ancho)

Todos los mensajes viajan en la trama de la @fig-trama, que ocupa 16 bytes más el cuerpo y 255 bytes como máximo. El origen y el destino son identificadores de nodo de 16 bits, tomados de los dos últimos bytes de la dirección MAC de la placa, y el destino `FFFF` significa todos los nodos que escuchen la trama. La época es un contador que el nodo guarda en memoria no volátil y que aumenta en cada arranque, y la secuencia aumenta con cada paquete. Junto con el origen identifican al paquete, y con ellas cada nodo descarta los repetidos.

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Formato de la trama LoRa, de 16 a 255 bytes, con el tamaño de cada campo en bytes. Los campos de más de un byte van en _little-endian_.],
  campos(
    campo([Tipo], [1], col-propio),
    campo([Origen], [2], col-propio),
    campo([Destino], [2], col-propio),
    campo([Época], [1], col-propio),
    campo([Secuencia], [2], col-propio),
    campo([Cuerpo, según el tipo de mensaje], [0 a 239], col-plataforma, ancho: 1fr),
    campo([Etiqueta HMAC], [8], col-terceros),
  ),
) <fig-trama>

La etiqueta es el comienzo del HMAC-SHA256 de la trama, calculado con una clave de red que comparten todos los nodos. En el cálculo entra además la versión del protocolo, que no viaja en la trama. Un nodo descarta entonces, sin ningún efecto, toda trama armada con otra clave, alterada en el camino o de otra versión del protocolo. Después revisa que el tipo sea conocido, que el largo del cuerpo sea válido para ese tipo y que el paquete no lleve su propio identificador como origen ni sea repetido.


La @tabla-mensajes lista los ocho tipos de mensaje con su cuerpo. Todos entran en una sola trama, y lo único que se fragmenta es la imagen.

#figure(caption: [Tipos de mensaje del protocolo. Entre paréntesis, el tamaño de cada campo del cuerpo en bytes.], {
  set par(justify: false)
  tabla(
    columns: (auto, 3cm, 1fr, 4cm),
    align: (left, left, left, left),
    hl,
    table.header([*Mensaje*], [*Destino*], [*Cuerpo*], [*Uso*]),
    hl,
    [#msg("HELLO")\ ```txt 0x01```],
    [Todos],
    [Versión activa (4) y versión disponible (4)],
    [Presencia (@sec-presencia)],
    [#msg("FRAGMENT")\ ```txt 0x20```],
    [Todos],
    [Versión de la imagen (4), índice (1), cantidad de fragmentos (1), tamaño del fragmento (1), fragmentos que le quedan a la ráfaga (1) y datos, hasta 231 bytes],
    [Parte de una imagen (@sec-distribucion)],
    [#msg("REPORT")\ ```txt 0x21```],
    [El nodo que envió el último fragmento],
    [Versión (4), tamaño (1) y cantidad (1) de los fragmentos, y mapa de bits de los faltantes (1 a 5)],
    [Pedido de fragmentos perdidos (@sec-distribucion)],
    [#msg("STATUS_REQUEST")\ ```txt 0x04```],
    [Todos o el nodo siguiente de la ruta],
    [Número del pedido (2), nodo que pide (2), nodo que tiene que responder o `FFFF` (2), largo de la ruta (1) y ruta (2 por nodo, hasta 8 nodos)],
    [Pedido de estado (@sec-pedido-estado)],
    [#msg("STATUS_REPLY")\ ```txt 0x05```],
    [El nodo anterior de la ruta],
    [Los campos del pedido y el estado del nodo: modelo de placa (1), versión activa (4), versión disponible (4), estado de la VM (1), paquetes transmitidos (4), cantidad de vecinos (1) y, por cada vecino, identificador (2), RSSI (1) y SNR (1)],
    [Respuesta de estado (@sec-pedido-estado)],
    [#msg("ECHO_REQUEST")\ ```txt 0x02```],
    [Un vecino],
    [Número de eco (2) y relleno hasta el largo pedido, de 4 a 239 bytes],
    [Medición de un enlace (@sec-mensajes-medicion)],
    [#msg("ECHO_REPLY")\ ```txt 0x03```],
    [El nodo que pidió el eco],
    [Número de eco (2), RSSI (1) y SNR (1) con que llegó el pedido, y relleno hasta el largo del pedido],
    [Respuesta de eco (@sec-mensajes-medicion)],
    [#msg("TEST")\ ```txt 0x10```],
    [Todos],
    [Corrida (2), posición (2), cantidad de paquetes (2), intervalo (2) y relleno, de 8 a 239 bytes],
    [Paquete numerado de una corrida (@sec-mensajes-medicion)],
    hl,
  )
}) <tabla-mensajes>

==== Presencia <sec-presencia>

Cada nodo difunde un #msg("HELLO") cada 10 s, con una variación al azar de ±20 % para que dos nodos no coincidan siempre, y otro apenas cambia su versión activa o su versión disponible. Un nodo toma como vecino a todo nodo del que recibe una trama válida, de cualquier tipo, y lo olvida si pasa 60 s sin escucharlo. El #msg("HELLO") lleva solo las dos versiones (@fig-hello) porque es lo que la red necesita para funcionar sin un panel conectado. Con ellas los vecinos deciden a quién enviarle una imagen y cuándo activarla.

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("HELLO"), de 8 bytes, con el tamaño de cada campo en bytes. Las dos versiones van en _little-endian_.],
  block(width: 60%, campos(
    campo([Versión activa], [4], col-propio, ancho: 1fr),
    campo([Versión disponible], [4], col-propio, ancho: 1fr),
  )),
) <fig-hello>

==== Imagen

La imagen es la unidad que se firma, se transfiere y se activa. Lleva una cabecera de 9 bytes, el programa de la VM y la firma Ed25519 del operador (@fig-imagen). La firma cubre la cabecera y el SHA-256 del programa, es decir, también la versión y el largo. La clave privada queda en la computadora del operador y los nodos solo tienen la clave pública, de modo que un nodo comprometido no puede autorizar un programa.

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Formato de la imagen, de 74 a 1097 bytes, con el tamaño de cada campo en bytes. Los campos de más de un byte van en _little-endian_.],
  campos(
    campo([`J5`], [2], col-propio),
    campo([Reservado], [1], col-propio),
    campo([Versión], [4], col-propio),
    campo([Largo], [2], col-propio),
    campo([Programa de la VM], [1 a 1024], col-plataforma, ancho: 1fr),
    campo([Firma Ed25519], [64], col-terceros),
  ),
) <fig-imagen>

La versión es un número de 32 bits y entre dos versiones siempre gana la mayor. La versión 0 es el programa de fábrica, que está vacío. Al firmar, el panel propone como versión la hora de la computadora en segundos, y por eso cada imagen nueva supera a las anteriores sin que el operador lleve la cuenta.

Un nodo acepta una imagen, llegue por la consola o por la radio, solo si el formato es correcto, la firma es válida y el programa pasa la validación de la VM (@sec-vm). Cada nodo guarda a lo sumo el programa de la versión activa, la imagen de la versión disponible, que es la única que envía, y una recepción en curso, siempre de una versión mayor que la disponible. Las imágenes se guardan en RAM, así que un nodo que se reinicia vuelve a la versión 0.

==== Distribución y activación de una imagen <sec-distribucion>

Una actualización tiene dos etapas. La *distribución* lleva la imagen a todos los nodos, que la guardan sin ejecutarla, y la *activación* hace que pasen a ejecutarla. La @fig-secuencia muestra las dos etapas entre dos nodos, con un fragmento perdido. El operador tiene el panel conectado al nodo A, que por eso es el nodo origen, y el nodo B es un vecino de A sin computadora.

#figure(
  placement: top,
  caption: [Secuencia de una actualización entre el nodo origen A y un vecino B, con un fragmento perdido. Las flechas punteadas son eventos de la consola.],
  {
    set text(size: 8pt)
    secuencia(
      (operador("op", [Operador]), nodo("a", [Nodo A], detalle: [origen]), nodo("b", [Nodo B])),
      (
        etapa[Distribución],
        accion("op", [#paso(1) Ensambla y firma la imagen $v$]),
        mensaje("op", "a", [#paso(2) #cmd("load_image")]),
        accion("a", [#paso(3) Verifica la imagen]),
        evento("a", "op", [`image`]),
        mensaje("a", "b", [#paso(4) #msg("HELLO") (disponible: $v$)]),
        mensaje("a", "b", [#msg("FRAGMENT") 0 a n (uno se pierde)]),
        mensaje("b", "a", [#paso(5) #msg("REPORT") (faltantes)]),
        mensaje("a", "b", [#msg("FRAGMENT") faltante]),
        accion("b", [#paso(6) Verifica la imagen]),
        mensaje("b", "a", [#msg("HELLO") (disponible: $v$)]),
        evento("a", "op", [`hello`]),
        etapa[Activación],
        mensaje("op", "a", [#paso(7) #cmd("activate") $v$]),
        accion("a", [Carga el programa en la VM]),
        mensaje("a", "b", [#paso(8) #msg("HELLO") (activa: $v$)]),
        accion("b", [Carga el programa en la VM]),
        mensaje("b", "a", [#msg("HELLO") (activa: $v$)]),
        evento("a", "op", [#paso(9) `hello`]),
      ),
    )
  },
) <fig-secuencia>

Para *distribuir* una imagen, un nodo la divide en *fragmentos* de hasta 231 bytes, cinco como máximo con ese tamaño. Cada fragmento lleva la versión, su posición y la cantidad total (@fig-fragment), de modo que alcanza por sí solo para ubicar sus bytes en la imagen, sin un anuncio previo que también podría perderse. Los manda todos seguidos, en una *ráfaga* dirigida a todos, y no guarda ningún estado por receptor. Un nodo envía la ráfaga completa de su imagen disponible en tres casos:

- cuando el operador la carga por la consola;
- una vez, cuando termina de recibirla por la radio;
- cuando el #msg("HELLO") de un vecino anuncia una versión disponible menor que la propia.

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("FRAGMENT"), de 9 a 239 bytes, con el tamaño de cada campo en bytes. El campo de restantes cuenta los fragmentos que le quedan a la ráfaga después de este.],
  campos(
    campo([Versión], [4], col-propio),
    campo([Índice], [1], col-propio),
    campo([Cantidad], [1], col-propio),
    campo([Tamaño], [1], col-propio),
    campo([Restantes], [1], col-propio),
    campo([Datos de la imagen], [1 a 231], col-plataforma, ancho: 1fr),
  ),
) <fig-fragment>

La *reparación* queda a cargo del receptor, que *pide* los fragmentos que le faltan. Cada fragmento indica cuántos le quedan a la ráfaga, y con eso el receptor calcula cuándo termina aunque se pierda el último. Si en ese momento le faltan bytes, envía un #msg("REPORT") (@fig-report) con el mapa de bits de los fragmentos faltantes al nodo del que recibió el último fragmento. Ese nodo responde solo con los fragmentos marcados, también dirigidos a todos, para que le sirvan a cualquier otro receptor. La imagen completa y verificada pasa a ser la versión disponible del receptor, que la anuncia en su #msg("HELLO").

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("REPORT"), de 7 a 11 bytes, con el tamaño de cada campo en bytes. El mapa lleva un bit por fragmento, en 1 si falta.],
  block(width: 60%, campos(
    campo([Versión], [4], col-propio),
    campo([Tamaño], [1], col-propio),
    campo([Cantidad], [1], col-propio),
    campo([Mapa de fragmentos faltantes], [1 a 5], col-plataforma, ancho: 1fr),
  )),
) <fig-report>

La orden de *activar* no es un mensaje propio, sino la versión activa que anuncia el #msg("HELLO"). Un nodo activa su versión disponible, si es mayor que la activa, en tres casos:

- cuando el operador lo ordena por la consola;
- cuando escucha un #msg("HELLO") que anuncia esa versión como activa;
- cuando completa la imagen y algún vecino ya anuncia esa versión como activa.

La primera activación la ordena el operador en el nodo conectado, y desde ahí avanza un salto con cada #msg("HELLO"). El panel habilita la orden cuando todos los nodos del grafo de conexiones anuncian la versión como disponible. El firmware no impone ese bloqueo, y así el operador puede forzar la activación en los nodos que ya tienen la imagen. Activar carga el programa en la VM y lo arranca enseguida. Ningún nodo vuelve por su cuenta a una versión anterior, de modo que para revertir o abortar una actualización el operador carga una versión nueva, que puede llevar el programa anterior.

Las mismas reglas resuelven los casos en que la actualización no ocurre como en la @fig-secuencia, sin mensajes ni estados adicionales. La @tabla-casos los reúne. Las figuras que le siguen muestran los dos que involucran a más mensajes, que son un nodo que se suma tarde (@fig-secuencia-tardio) y dos actualizaciones simultáneas (@fig-secuencia-concurrente).

#figure(caption: [Casos de una actualización y regla del protocolo que resuelve cada uno.], {
  set par(justify: false)
  tabla(
    columns: (1fr, 2.3fr),
    align: (left, left),
    hl,
    table.header([*Caso*], [*Cómo lo resuelve el protocolo*]),
    hl,
    [Se pierden fragmentos de la ráfaga],
    [El receptor los pide con un reporte y el nodo que envía repite solo esos (@fig-secuencia). Si se pierde el último, el receptor igual sabe cuándo terminó la ráfaga, por la cuenta de fragmentos restantes que trae cada uno],
    [Se pierde el reporte o la reparación],
    [El receptor repite el reporte si no recibe ningún fragmento en un plazo igual al tiempo de aire del reporte más el de un fragmento, más 500 ms. No hay un límite de rondas],
    [Varios receptores con faltantes distintos],
    [Cada uno envía su reporte. Los fragmentos reparados van dirigidos a todos, y los pedidos que llegan durante una ráfaga se suman a ella],
    [El nodo que envía se apaga o se aleja],
    [El receptor deja de reportar cuando ese nodo sale de su tabla de vecinos, a los 60~s. Conserva los bytes recibidos y completa la imagen con la ráfaga de cualquier otro vecino, aunque use otro tamaño de fragmento],
    [Un nodo no recibe nada de la ráfaga, se enciende después o se reinicia],
    [Su #msg("HELLO") anuncia una versión disponible menor y cualquier vecino que tenga una mayor le envía la imagen. La activa apenas la completa si un vecino ya la ejecuta (@fig-secuencia-tardio)],
    [Un nodo está fuera del alcance del nodo origen],
    [Cada nodo que completa la imagen la reenvía una vez, y la activación avanza un salto con cada #msg("HELLO")],
    [Se pierde el #msg("HELLO") que anuncia la activación],
    [El vecino activa con el #msg("HELLO") periódico siguiente],
    [El nodo origen se reinicia antes de la activación],
    [Recupera la imagen de sus vecinos, como cualquier nodo que se reinicia, y el operador puede dar la orden desde cualquier nodo],
    [Dos imágenes en la red a la vez],
    [Gana la versión mayor. Un nodo ignora los fragmentos de una versión que no supera a su versión disponible y abandona una recepción en curso ante un fragmento de una versión mayor (@fig-secuencia-concurrente)],
    [Dos imágenes distintas con la misma versión],
    [El protocolo no las distingue. Un nodo que mezcla fragmentos de las dos rechaza la firma y vuelve a esperar la imagen. El panel lo evita al proponer como versión la hora de la computadora],
    [Imagen con el formato, la firma o el programa inválidos],
    [Por la consola, el nodo la rechaza con un error. Por la radio, la descarta entera al completarla y vuelve a esperar esa versión],
    [Trama alterada o de alguien sin la clave de red],
    [No pasa la verificación de la etiqueta y se descarta antes de interpretarla],
    [El programa nuevo falla al ejecutarse],
    [El nodo sigue en la red y no vuelve a la versión anterior (@sec-vm). El operador carga una versión nueva, con el programa corregido o con el anterior],
    [Un nodo está en una medición de radio],
    [Mientras tiene los #msg("HELLO") suspendidos no envía fragmentos ni reportes, pero sigue recibiendo. Al terminar retoma las ráfagas y los reportes pendientes],
    hl,
  )
}) <tabla-casos>

En la @fig-secuencia-tardio, si B ya había escuchado un #msg("HELLO") de A antes de completar la imagen, la activa en ese mismo momento y no espera al #msg("HELLO") siguiente.

#grid(
  columns: (0.9fr, 1.1fr),
  column-gutter: 1cm,
  align: top,
  [#figure(
    caption: [Nodo que se suma tarde. B se reinicia cuando su vecino A ya ejecuta la versión $v$, recibe la imagen por su propio #msg("HELLO") y la activa autónomamente.],
    {
      set text(size: 8pt)
      secuencia(
        (nodo("a", [Nodo A], detalle: [con $v$ activa]), nodo("b", [Nodo B])),
        (
          accion("b", [Arranca con la versión 0]),
          mensaje("b", "a", [#msg("HELLO") (activa: 0, disponible: 0)]),
          mensaje("a", "b", [#msg("FRAGMENT") 0 a n de $v$]),
          accion("b", [Verifica la imagen]),
          mensaje("b", "a", [#msg("HELLO") (activa: 0, disponible: $v$)]),
          mensaje("a", "b", [#msg("HELLO") periódico (activa: $v$)]),
          accion("b", [Carga el programa en la VM]),
          mensaje("b", "a", [#msg("HELLO") (activa: $v$, disponible: $v$)]),
        ),
      )
    },
  ) <fig-secuencia-tardio>],
  [#figure(
    caption: [Dos actualizaciones simultáneas en una red de tres nodos en línea, con $v' > v$. La red converge a $v'$.],
    {
      set text(size: 8pt)
      secuencia(
        (nodo("a", [Nodo A]), nodo("b", [Nodo B]), nodo("c", [Nodo C])),
        (
          accion("a", [Recibe $v$ por la consola]),
          accion("c", [Recibe $v'$ por la consola]),
          mensaje("a", "b", [Ráfaga de $v$]),
          mensaje("c", "b", [Ráfaga de $v'$]),
          accion("b", [Abandona $v$ y completa $v'$]),
          mensaje("b", "a", [#msg("HELLO") (disponible: $v'$) y ráfaga de $v'$]),
          accion("a", [Reemplaza $v$ por $v'$]),
          mensaje("a", "b", [#msg("HELLO") (disponible: $v'$)]),
        ),
      )
    },
  ) <fig-secuencia-concurrente>],
)

==== Pedido de estado <sec-pedido-estado>

El #msg("HELLO") llega solo a los vecinos. Para conocer el estado de los demás nodos, el nodo conectado lo pide cuando el panel se lo ordena. La ruta, que es la lista ordenada de los nodos que retransmiten el pedido, viaja dentro del mensaje y ningún nodo la guarda. Cada retransmisión es una trama nueva del nodo que la emite, con su propio origen y su propia secuencia.

El #msg("STATUS_REQUEST") lleva el número del pedido, el nodo que pide, el nodo que tiene que responder y la ruta (@fig-status-request). El #msg("STATUS_REPLY") repite esos campos y agrega el estado del nodo que responde, con el RSSI y el SNR con que escucha a cada vecino (@fig-status-reply).

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("STATUS_REQUEST"), de 7 a 23 bytes, con el tamaño de cada campo en bytes. El nodo que responde es `FFFF` en el pedido a todos, y la ruta lleva 2 bytes por nodo, hasta 8 nodos.],
  campos(
    campo([Número], [2], col-propio),
    campo([Nodo que pide], [2], col-propio),
    campo([Nodo que responde], [2], col-propio),
    campo([Largo de la ruta], [1], col-propio),
    campo([Ruta], [0 a 16], col-plataforma, ancho: 1fr),
  ),
) <fig-status-request>

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("STATUS_REPLY"), de 22 a 102 bytes, con el tamaño de cada campo en bytes. Por cada vecino, hasta 16, lleva el identificador (2), el RSSI (1) y el SNR (1).],
  campos(
    campo([Campos del pedido], [7 a 23], col-plataforma),
    campo([Modelo], [1], col-propio),
    campo([Versión activa], [4], col-propio),
    campo([Versión disponible], [4], col-propio),
    campo([VM], [1], col-propio),
    campo([Transmitidos], [4], col-propio),
    campo([Vecinos], [1], col-propio),
    campo([Estado de cada vecino], [0 a 64], col-plataforma, ancho: 1fr),
  ),
) <fig-status-reply>

En el pedido a todos los nodos (@fig-estado-todos), el nodo conectado difunde un #msg("STATUS_REQUEST") con la ruta vacía. Cada nodo que lo recibe lo atiende una sola vez, para lo cual lo vuelve a difundir con su identificador agregado al final de la ruta y responde con su estado. La respuesta lleva la ruta del pedido y la recorre hacia atrás, salto a salto, hasta el nodo que pidió. El panel recibe así el estado de cada nodo junto con el camino por el que llegó, y con eso arma el grafo de conexiones. Como después de un pedido muchos nodos tienen algo para transmitir a la vez, cada uno espera un tiempo al azar antes de retransmitir y otro antes de responder, que crece con su cantidad de vecinos.

#figure(
  placement: top,
  caption: [Pedido de estado a todos los nodos en una red de tres nodos en línea. A es el nodo conectado al panel y no escucha a C.],
  {
    set text(size: 8pt)
    secuencia(
      (operador("op", [Operador]), nodo("a", [Nodo A]), nodo("b", [Nodo B]), nodo("c", [Nodo C])),
      pesos: (0.95, 1, 1.3),
      (
        mensaje("op", "a", [#cmd("status_request")]),
        mensaje("a", "b", [#msg("STATUS_REQUEST") (ruta vacía)]),
        mensaje("b", "c", [#msg("STATUS_REQUEST") (ruta: B)]),
        mensaje("b", "a", [#msg("STATUS_REPLY") (estado de B)]),
        evento("a", "op", [`status_reply` de B]),
        mensaje("c", "b", [#msg("STATUS_REPLY") (estado de C, ruta: B)]),
        mensaje("b", "a", [#msg("STATUS_REPLY") retransmitido]),
        evento("a", "op", [`status_reply` de C, vía B]),
        mensaje("c", "b", [#msg("STATUS_REQUEST") (ruta: B, C), que B ignora]),
      ),
    )
  },
) <fig-estado-todos>

En el pedido a un nodo (@fig-estado-nodo), el panel usa una ruta que conoce por una respuesta anterior. El pedido va dirigido salto a salto, solo responde ese nodo y nadie espera, así que su tiempo de ida y vuelta (RTT) mide la latencia según la cantidad de saltos (M4).

#figure(
  placement: top,
  caption: [Pedido de estado al nodo C a través de B, por una ruta conocida.],
  {
    set text(size: 8pt)
    secuencia(
      (operador("op", [Operador]), nodo("a", [Nodo A]), nodo("b", [Nodo B]), nodo("c", [Nodo C])),
      pesos: (1.25, 1, 1.05),
      (
        mensaje("op", "a", [#cmd("status_request C B")]),
        mensaje("a", "b", [#msg("STATUS_REQUEST") (nodo: C, ruta: B)]),
        mensaje("b", "c", [#msg("STATUS_REQUEST") retransmitido]),
        mensaje("c", "b", [#msg("STATUS_REPLY") (estado de C, ruta: B)]),
        mensaje("b", "a", [#msg("STATUS_REPLY") retransmitido]),
        evento("a", "op", [`status_reply` con el RTT]),
      ),
    )
  },
) <fig-estado-nodo>

Ni los pedidos ni las respuestas se reparan. Si la respuesta a un pedido dirigido no llega en el plazo, el nodo informa la pérdida. El panel repite el pedido a todos cada 30 s mientras está conectado, conserva entretanto el último estado conocido de cada nodo y quita del grafo de conexiones al que no responde en 100 s. Una ruta admite hasta 8 nodos intermedios, y un cuerpo cuya ruta repite un nodo es inválido, de modo que ninguna trama circula sin fin. Mientras un nodo envía o recibe una ráfaga, sus pedidos y sus respuestas esperan.

==== Mensajes de medición <sec-mensajes-medicion>

El eco mide un enlace. Un nodo le envía a un vecino un #msg("ECHO_REQUEST") de un largo elegido (@fig-echo-request) y el vecino responde enseguida con un #msg("ECHO_REPLY") del mismo largo, que lleva el RSSI y el SNR con que recibió el pedido (@fig-echo-reply). De ahí salen el RTT y la calidad del enlace en los dos sentidos.

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("ECHO_REQUEST"), de 4 a 239 bytes, con el tamaño de cada campo en bytes. El relleno son ceros hasta el largo elegido.],
  campos(
    campo([Número de eco], [2], col-propio),
    campo([Relleno], [2 a 237], col-plataforma, ancho: 1fr),
  ),
) <fig-echo-request>

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("ECHO_REPLY"), del mismo largo que el pedido, con el tamaño de cada campo en bytes.],
  campos(
    campo([Número de eco], [2], col-propio),
    campo([RSSI], [1], col-propio),
    campo([SNR], [1], col-propio),
    campo([Relleno], [0 a 235], col-plataforma, ancho: 1fr),
  ),
) <fig-echo-reply>

Una corrida es una serie de paquetes #msg("TEST") numerados (@fig-test), con la que el receptor calcula la fracción entregada. Ni el eco ni la corrida se reparan, porque miden el canal tal como es. Durante una corrida, el emisor y los receptores suspenden sus #msg("HELLO").

#figure(
  kind: image,
  supplement: [Figura],
  caption: [Cuerpo del #msg("TEST"), de 8 a 239 bytes, con el tamaño de cada campo en bytes. El intervalo es el tiempo, en milisegundos, entre el fin de un paquete y el comienzo del siguiente.],
  campos(
    campo([Corrida], [2], col-propio),
    campo([Posición], [2], col-propio),
    campo([Cantidad], [2], col-propio),
    campo([Intervalo], [2], col-propio),
    campo([Relleno], [0 a 231], col-plataforma, ancho: 1fr),
  ),
) <fig-test>

#pagebreak()
=== Micro VM <sec-vm>

La micro VM es el intérprete que ejecuta en cada nodo el programa activo. Es una máquina de registros para cálculo con enteros, propia del proyecto y diseñada para que un programa defectuoso no saque al nodo de la red. El panel incluye un ensamblador y un intérprete de referencia con la misma semántica. El conjunto de instrucciones completo, con su codificación, está en el @apendice-instrucciones.

==== Estado

La @tabla-vm-estado indica todo el estado de la máquina. No tiene memoria de datos, de modo que lo único que un programa conserva está en sus cuatro registros.

#figure(caption: [Estado de la micro VM.], {
  tabla(
    columns: (auto, 1fr),
    align: (left, left),
    hl,
    table.header([*Elemento*], [*Descripción*]),
    hl,
    [Registros R1 a R4],
    [Enteros de 32 bits con signo.\ Conservan su valor cuando el programa vuelve a empezar y cuando se activa otro.],
    [Contador de programa],
    [Dirección de la próxima instrucción, desde 0.],
    [Pila de retorno],
    [8 niveles, para las llamadas a subrutinas. Se vacía cada vez que el programa arranca.],
    [Memoria de programa],
    [Hasta 1024 bytes.],
    [Pines],
    [Tres pines digitales, numerados de 0 a 2. Quedan sin configurar cada vez que el programa arranca.],
    hl,
  )
}) <tabla-vm-estado>

==== Ejecución

El programa arranca en la dirección 0 apenas se activa y corre sin fin, sin un tick periódico ni un tope de instrucciones. El bucle principal del firmware (@sec-firmware) ejecuta 64 instrucciones por pasada y entre un bloque y el siguiente atiende la radio y la consola, de modo que un lazo infinito no demora al resto del nodo. La @fig-vm-estados muestra los estados por los que pasa el programa.

#figure(
  caption: [Estados del programa en la micro VM. La activación de otra versión lleva a «En ejecución» desde cualquier estado.],
  {
    set text(size: 7.5pt)
    set par(justify: false)
    let estado(titulo, detalle) = stack(
      dir: ttb,
      spacing: 3pt,
      align(center, text(weight: "bold", size: 8pt, titulo)),
      align(center, text(size: 6.5pt, detalle)),
    )
    let caja(color) = (fill: color.fill, stroke: 0.8pt + color.stroke, width: 3.5cm)
    let et(cuerpo) = text(size: 6.5pt, cuerpo)
    diagram(
      spacing: (2.2cm, 1.6cm),
      node-shape: rect,
      node-corner-radius: 4pt,
      node-inset: 6pt,
      label-sep: 2pt,
      node((0, 0), estado([Sin programa], [Versión 0, de fábrica]), name: <vacio>, ..caja(col-plataforma)),
      node((1, 0), estado([En ejecución], [64 instrucciones por pasada]), name: <corre>, ..caja(col-propio)),
      node((2, 0), estado([En espera], [El nodo sigue atendiendo la radio]), name: <espera>, ..caja(col-propio)),
      node((1, 1), estado([Detenido], [Hasta el arranque siguiente]), name: <detenido>, ..caja(col-terceros)),
      edge(<vacio>, <corre>, "->", et[Activación]),
      edge(<corre>, <espera>, "->", et[`SLEEP` n o `PRINT`], bend: 20deg),
      edge(<espera>, <corre>, "->", et[n ms, o 100 ms], bend: 20deg),
      edge(<corre>, <detenido>, "->", et[`HALT` o falla], bend: 20deg),
      edge(<detenido>, <corre>, "->", et[10 s, desde\ la dirección 0], bend: 20deg),
    )
  },
) <fig-vm-estados>

Tres instrucciones marcan el ritmo del programa:

- `SLEEP` n lo detiene durante n milisegundos, sin detener el nodo.
- `PRINT` muestra un registro en el OLED y lo emite por la consola. Después la VM no avanza durante 100 ms, así un lazo que imprime no satura la consola y ninguna salida se pierde.
- `HALT` detiene el programa, igual que una falla. A los 10 s vuelve a arrancar desde la dirección 0, con los registros que tenía, la pila de retorno vacía y los pines sin configurar.

==== Instrucciones

Las 34 instrucciones ocupan de 1 a 6 bytes cada una. Empiezan con un byte de código de operación y siguen con sus operandos, que son registros, enteros de 32 bits o direcciones absolutas de 16 bits. La @tabla-vm-grupos las agrupa. Las aritméticas y las lógicas tienen dos variantes, una que opera con un valor inmediato y otra con un segundo registro. Las sumas, las restas y los productos dan la vuelta en complemento a dos. Los saltos condicionales evalúan un solo registro, por lo que para comparar dos valores hay que restarlos antes.

#figure(caption: [Grupos de instrucciones de la micro VM.], {
  tabla(
    columns: (auto, 1fr),
    align: (left, left),
    hl,
    table.header([*Grupo*], [*Instrucciones*]),
    hl,
    [Configuración y espera],
    [`HALT`, `PRINT`, `LOAD` y `SLEEP`.],
    [Aritméticas],
    [Suma, resta, producto, cociente y resto, con un inmediato (`ADDI`) o con un registro (`ADDR`).],
    [Lógicas],
    [`AND`, `OR`, `XOR` y desplazamientos para inmediatos y registros más `NOT`.],
    [Control],
    [Salto incondicional (`JMP`), saltos según un registro (`JZ`, `JNZ` y `JNEG`) y subrutinas (`CALL` y `RET`).],
    [Pines],
    [Modo (`PINM`), lectura (`PINR`) y escritura (`PINW`) de un pin.],
    hl,
  )
}) <tabla-vm-grupos>

==== Pines

Las instrucciones de pines reciben el número del pin de la VM y no el del GPIO, y cada placa lo traduce a un GPIO propio (@sec-hardware). Así una misma imagen se comporta igual en los dos modelos de placa. `PINM` configura un pin como entrada o como salida, `PINR` lee su nivel y `PINW` lo escribe. Un pin solo se usa después de configurarlo y, como todos quedan sin configurar en cada arranque, ninguno queda manejado por un programa anterior.

==== Validación y fallas

Un programa pasa por dos controles. El primero ocurre antes de aceptarlo. El panel, al ensamblarlo, y cada nodo, al verificar la imagen, lo recorren entero y lo rechazan si tiene un defecto, que puede ser un código de operación desconocido, un registro que no existe, una instrucción cortada por el final del programa o un salto a una dirección que no es el comienzo de una instrucción. Una imagen con un programa defectuoso nunca llega a ser la versión disponible de un nodo.

El segundo control ocurre durante la ejecución y detecta las fallas que no pueden conocerse de antemano, como una división por cero. La @tabla-vm-fallas las lista con su causa. Una falla detiene el programa en la instrucción que falló. El nodo la muestra en el OLED, la emite por la consola y la informa en su respuesta de estado, con lo que el panel la marca en el grafo de conexiones aunque el nodo esté a varios saltos. El programa vuelve a arrancar a los 10 s y mientras tanto el nodo sigue en la red, sin volver a una versión anterior.

==== Ensamblador e intérprete de referencia

El operador escribe el programa en un lenguaje ensamblador, con una instrucción por línea y etiquetas como destino de los saltos (@apendice-instrucciones), y el panel lo ensambla antes de firmarlo. El intérprete de referencia del panel ejecuta el mismo programa y muestra los registros, las salidas y los pines. Cada salida de un nodo lleva su número desde la activación, y el panel compara la salida n del nodo conectado con la salida n del intérprete, que es como se mide la correctitud de la VM (M5). Un programa que lee pines depende del circuito, así que para compararlo hay que darle al intérprete los mismos niveles de entrada. La @sec-desarrollo-vm desarrolla un ejemplo.

#pagebreak()
== Conexiones del hardware <sec-hardware>

Todo el hardware de un nodo está integrado en la placa Heltec: el microcontrolador, el transceptor LoRa, el OLED, el puente USB y el cargador de la batería. Las únicas conexiones externas son el cable USB a la computadora o a la fuente, la antena en el conector IPEX y, para el objetivo secundario, la batería en el conector SH1.25-2. La @fig-conexiones-v2 y la @fig-conexiones-v43 muestran cómo se conectan internamente las partes que maneja el firmware; los números de GPIO de cada conexión son los que define la variante de cada placa en el core de Arduino para ESP32 @espressif_core.

#let conexiones(mcu, radio, oled, usb-label, pines, etapa: none, antena-label: [RF], control-label: none) = {
  set text(size: 7pt)
  set par(justify: false)
  let caja(titulo, cuerpo, color) = (
    stack(dir: ttb, spacing: 2pt, align(center, text(weight: "bold", size: 8pt, titulo)), align(center, cuerpo)),
    (fill: color.fill, stroke: 0.8pt + color.stroke, width: 2.55cm),
  )
  let etiqueta(color, cuerpo) = text(fill: color, size: 6.5pt, cuerpo)
  let (oled-cuerpo, oled-estilo) = caja(oled.at(0), oled.at(1), col-oled)
  let (mcu-cuerpo, mcu-estilo) = caja(mcu.at(0), mcu.at(1), col-mcu)
  let (radio-cuerpo, radio-estilo) = caja(radio.at(0), radio.at(1), col-radio)
  let (usb-cuerpo, usb-estilo) = caja([Puerto USB], [A la computadora\ o a la fuente de 5 V], col-usb)
  let (power-cuerpo, power-estilo) = caja([Alimentación], [Cargador y\ regulador de 3,3 V], col-power)
  let (bat-cuerpo, bat-estilo) = caja([Conector SH1.25-2], [Batería 3,7 V\ (_secundario_)], col-power)
  let (ant-cuerpo, ant-estilo) = caja([Antena 915 MHz], [Conector IPEX], col-antena)
  let (pines-cuerpo, pines-estilo) = caja([Pines de la VM], pines, col-panel)
  let antena-pos = if etapa == none { (3, 1) } else { (3, 0) }
  let nodos = (
    node((0, 0), usb-cuerpo, name: <usb>, ..usb-estilo),
    node((1, 0), power-cuerpo, name: <power>, ..power-estilo),
    node((2, 0), bat-cuerpo, name: <bat>, ..bat-estilo),
    node((1, 1), mcu-cuerpo, name: <mcu>, ..mcu-estilo),
    node((2, 1), radio-cuerpo, name: <radio>, ..radio-estilo),
    node((1, 2), oled-cuerpo, name: <oled>, ..oled-estilo),
    node((0, 2), pines-cuerpo, name: <pines>, ..pines-estilo),
    node(antena-pos, ant-cuerpo, name: <antena>, ..ant-estilo),
  )
  let aristas = (
    edge(<usb>, <power>, "->", etiqueta(bus-power)[5 V], stroke: bus-power, label-side: left),
    edge(<bat>, <power>, "->", etiqueta(bus-power)[3,7 V], stroke: bus-power, label-side: right),
    edge(<power>, <mcu>, "->", etiqueta(bus-power)[3,3 V a toda la placa], stroke: bus-power, label-side: left),
    edge(
      <usb>,
      (0, 1),
      <mcu>,
      "<->",
      etiqueta(bus-usb, usb-label),
      stroke: bus-usb,
      label-pos: 0.75,
      label-side: right,
    ),
    edge(<mcu>, <oled>, "<->", etiqueta(bus-i2c)[I2C, reset\ y Vext], stroke: bus-i2c, label-side: right),
    edge(<mcu>, <radio>, "<->", etiqueta(bus-spi)[SPI, reset\ e interrupción], stroke: bus-spi, label-side: left),
    edge(<mcu>, <pines>, "<->", etiqueta(col-panel.stroke)[GPIO], stroke: col-panel.stroke, label-side: right),
  )
  if etapa == none {
    aristas.push(edge(<radio>, <antena>, "-", etiqueta(bus-rf, antena-label), stroke: bus-rf, label-side: left))
  } else {
    let (fe-cuerpo, fe-estilo) = caja(etapa.at(0), etapa.at(1), col-rf)
    nodos.push(node((3, 1), fe-cuerpo, name: <fe>, ..fe-estilo))
    aristas.push(edge(<radio>, <fe>, "-", etiqueta(bus-rf, antena-label), stroke: bus-rf, label-side: left))
    aristas.push(edge(<fe>, <antena>, "-", etiqueta(bus-rf)[RF], stroke: bus-rf, label-side: right))
    aristas.push(edge(
      <mcu>,
      (1, 1.55),
      (3, 1.55),
      <fe>,
      "->",
      etiqueta(bus-control, control-label),
      stroke: (paint: bus-control, dash: "dashed"),
      label-pos: 0.55,
      label-side: right,
    ))
  }
  diagram(
    spacing: (1.75cm, 1.25cm),
    node-shape: rect,
    node-corner-radius: 3pt,
    node-inset: 5pt,
    label-sep: 2pt,
    edge-stroke: 0.9pt,
    ..nodos,
    ..aristas,
  )
}

#figure(
  caption: [Conexiones internas de la Heltec WiFi LoRa 32 V2 que usa el firmware.],
  conexiones(
    ([ESP32], [2 × 240 MHz\ 4 MB de flash]),
    ([SX1276], [Transceptor LoRa\ salida PA_BOOST, 2 a 20 dBm]),
    ([OLED SSD1306], [128 × 64, I2C]),
    [UART0 por el\ puente CP2102],
    [0: GPIO 25, LED blanco\ 1: GPIO 22\ 2: GPIO 23],
    antena-label: [RF\ (PE4259)],
  ),
) <fig-conexiones-v2>

#figure(
  caption: [Conexiones internas de la Heltec WiFi LoRa 32 V4.3 que usa el firmware.],
  conexiones(
    ([ESP32-S3R2], [2 × 240 MHz\ 16 MB de flash, 2 MB de PSRAM]),
    ([SX1262], [Transceptor LoRa con TCXO\ −9 a 17 dBm]),
    ([OLED SSD1315], [128 × 64, I2C]),
    [USB CDC nativo],
    [0: GPIO 35, LED blanco\ 1: GPIO 47\ 2: GPIO 48],
    etapa: ([KCT8103L], [Etapa de RF: PA de 11 a 13 dB\ y LNA de 21 dB]),
    antena-label: [RF y\ DIO2 → CPS],
    control-label: [LDO, CSD y CTX: alimentación, habilitación y modo del LNA],
  ),
) <fig-conexiones-v43>

En la V4.3, la etapa de RF KCT8103L se controla con tres GPIO del ESP32-S3 y con la línea DIO2 del SX1262: el firmware la alimenta, la habilita y decide con CTX si en recepción interviene el LNA o queda puenteado, y el transceptor sube CPS solo mientras transmite. Con el LNA activo, una señal de más de unos −21 dBm en la antena satura el SX1262 y puede dañarlo; sobre la mesa, a un metro, una V2 a 20 dBm llega con unos −8 dBm. Por eso la V4.3 arranca con el LNA puenteado y el panel no permite cambiarlo.

Los tres pines de la micro VM (@sec-vm) corresponden en cada placa a los GPIO que indican las dos figuras. El pin 0 es el LED blanco de la placa y los otros dos sirven para conectar un circuito externo. Se eligieron entre los GPIO que el firmware no usa y que no intervienen en el arranque, de modo que un programa no puede apagar la radio ni reiniciar el nodo.

== Cumplimiento de funcionalidades y requerimientos <sec-cumplimiento>

La @tabla-cumplimiento indica el estado de cada requerimiento de la @sec-propuesta en el sistema entregado. Dieciocho se cumplen y uno, RF6, se modificó. Las observaciones indican cómo lo hace el sistema y, donde corresponde, en qué se aparta de lo previsto en el plan por las decisiones de la @sec-decisiones.

#figure(caption: [Estado de los requerimientos en el sistema entregado.], {
  tabla(
    columns: (auto, auto, 1fr),
    align: (left, left, left),
    hl,
    table.header([*Requerimiento*], [*Estado*], [*Observaciones*]),
    hl,
    [RF1. Ejecución continua],
    [Cumplido],
    [El programa activo corre sin fin en cada nodo. Sus salidas se observan en la consola del nodo, a la que el panel se conecta por USB o por WiFi, y en su OLED. De los demás nodos, el panel muestra la versión y el estado de la VM],
    [RF2. Carga],
    [Cumplido],
    [Cualquier nodo acepta una imagen por USB o por WiFi, con el mismo firmware],
    [RF3. Distribución],
    [Cumplido],
    [El receptor reporta los fragmentos que le faltan hasta completar la imagen y verifica la firma de la imagen entera antes de aceptarla],
    [RF4. Activación coordinada],
    [Cumplido,\ con cambios],
    [La orden la da el operador y no el nodo origen. El panel la habilita cuando todos los nodos del grafo de conexiones anuncian la versión como disponible],
    [RF5. Confirmación],
    [Cumplido],
    [El panel informa qué nodos ejecutan la versión nueva y cuáles todavía no, y ofrece la activación forzada. Una actualización se aborta con la carga de una versión nueva],
    [RF6. Convergencia],
    [Modificado],
    [Entre dos versiones siempre gana la mayor y la red converge a ella. La detección de dos imágenes distintas con la misma versión no se implementó (@tabla-decisiones). El panel propone como versión la hora de la computadora y no deja firmar una que no supere a la disponible, de modo que dos imágenes distintas no comparten versión],
    [RF7. Aislamiento de fallas],
    [Cumplido],
    [Un lazo infinito no demora la radio. Una falla detiene el programa, que vuelve a arrancar a los 10 s, y queda visible en la consola, en el OLED y en la respuesta de estado del nodo],
    [RF8. Verificabilidad],
    [Cumplido],
    [El panel ejecuta el mismo programa en su intérprete de referencia y compara cada salida del nodo conectado con la esperada],
    [RF9. Reinicio],
    [Cumplido],
    [Las imágenes se guardan en RAM. Un nodo que se reinicia arranca con el programa de fábrica, se anuncia, recibe la imagen de sus vecinos y la activa cuando alguno la anuncia como activa],
    [RF10. Observabilidad],
    [Cumplido],
    [Desde cualquier nodo se ven las versiones, las fallas de la VM, los enlaces y la ruta de todos los nodos de la red, y el avance de la actualización según la versión que anuncia cada uno. Las salidas del programa se ven en el nodo conectado],
    [RF11. Registro de métricas],
    [Cumplido],
    [El panel registra y exporta todos los eventos, de los que salen las métricas, y calcula M1, M2 y M3. M7 se toma de la compilación],
    [RF12. Autenticidad],
    [Cumplido],
    [Firma Ed25519 del operador en cada imagen y etiqueta HMAC en cada trama. El repositorio trae un par de claves de desarrollo, que una red real reemplaza por el propio],
    [RF13. Alcance multisalto\ (_secundario_)],
    [Cumplido],
    [La imagen y la activación avanzan de vecino en vecino con los #msg("HELLO")],
    [RF14. Descubrimiento\ (_secundario_)],
    [Cumplido],
    [Cada nodo arma su tabla de vecinos con los #msg("HELLO") y olvida al que no escucha en 60 s. El panel conoce a los nodos lejanos con el pedido de estado],
    [RNF1. Tiempo],
    [Cumplido],
    [La VM cede el control cada 64 instrucciones. La imagen más grande ocupa cinco fragmentos, alrededor de 0,5 s de aire con la modulación por defecto],
    [RNF2. Autonomía],
    [Cumplido],
    [El panel funciona sin Internet. La distribución y la propagación de la activación ocurren entre los nodos, sin la computadora],
    [RNF3. Uniformidad],
    [Cumplido],
    [Un único código fuente, sin roles, compilado para cada modelo de placa],
    [RNF4. Entregables],
    [Cumplido],
    [El firmware es un sketch de Arduino y el panel, una PWA para navegadores basados en Chromium],
    [RNF5. Regulación],
    [Cumplido],
    [El sistema opera en canales de 500 kHz dentro de la banda de 915 a 928 MHz, que son los parámetros por defecto del firmware, y el panel advierte cuando se elige otro ancho de banda o una potencia mayor que la admitida],
    hl,
  )
}) <tabla-cumplimiento>

El estado de cada fila se apoya en las pruebas automáticas del repositorio y en el uso del sistema sobre las placas. Las pruebas del firmware se ejecutan en la computadora y conectan varios nodos por una red simulada, sobre la que ejercitan, entre otros casos, una actualización entre dos nodos con un fragmento perdido y su reparación, y los pedidos de estado en una línea de cuatro nodos.

El sistema completo se demostró además en campo, con cuatro nodos en línea (@sec-mediciones-actualizacion). El pedido de estado alcanzó a un nodo a tres saltos, una imagen cargada en un extremo llegó a los cuatro nodos y se activó hasta el más lejano, y la falla de un programa quedó visible desde el panel.

En cuanto a los objetivos secundarios, la extensión a una red en malla está implementada (RF13 y RF14) y se probó en esa misma salida. En esa prueba no se llegó a medir M1, M2 y M3 de manera sistemática, con todas las disposiciones de nodos y los parámetros de radio previstos (@sec-mediciones-actualizacion). Para el nodo portable se usó una batería Li-ion 18650. La placa admite además baterías LiPo de 3,7 V y un panel solar que las cargue, con lo que el nodo puede funcionar sin alimentación externa.

Sobre lo previsto en el plan se agregaron estas funcionalidades:

- la conexión del panel a un nodo por WiFi, pedida por la cátedra (@sec-cambios-catedra);
- las instrucciones de la VM que leen y escriben pines GPIO, con las que un programa actúa sobre el LED de la placa o sobre un circuito externo (@sec-hardware);
- el pedido de estado con la ruta en el mensaje, con el que el panel arma el grafo de conexiones de toda la red y mide la latencia según la cantidad de saltos;
- la prueba de capacidad y la prueba de comunicación en campo, que no estaban en el plan y con las que se hicieron las mediciones de radio del @apendice-mediciones;
- la reversión desde el panel, que recupera el programa activo de un nodo para volver a firmarlo.
