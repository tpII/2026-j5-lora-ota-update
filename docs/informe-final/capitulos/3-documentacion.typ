#import "../utils/report_helpers.typ": *

= Documentación del software <sec-software>

== Organización del repositorio <sec-repositorio>

Todo el código fuente y la configuración del proyecto están en el repositorio de la cátedra (@sec-enlaces), organizados como indica la @tabla-repositorio. El firmware y el panel de control son dos programas independientes que comparten un contrato. El archivo ```txt firmware/protocol/contract.json``` reúne los tamaños, los códigos, los rangos y los plazos del protocolo, la tabla de comandos de la consola y los nombres de los eventos, y el generador de ```txt tools/``` escribe a partir de él un archivo de constantes para cada programa.

#figure(caption: [Carpetas y archivos de la raíz del repositorio.], {
  tabla(
    columns: (auto, 1fr),
    align: (left, left),
    hl,
    table.header([*Ruta*], [*Contenido*]),
    hl,
    [```txt firmware/```],
    [Firmware de los nodos, como sketch de Arduino: ```txt firmware.ino```, el código en ```txt src/```, las pruebas en ```txt tests/``` y los perfiles de compilación en ```txt sketch.yaml``` (@sec-firmware)],
    [```txt firmware/protocol/```],
    [Contrato del protocolo, vectores de prueba compartidos con el panel y par de claves de desarrollo del operador],
    [```txt control/```],
    [Panel de control: aplicación web en TypeScript con Svelte (@sec-panel)],
    [```txt tools/```],
    [Generador de las fuentes del contrato, captura automática de pantallas del panel y configuración del editor],
    [```txt docs/protocol/```],
    [Contratos en prosa: parámetros de radio, trama, imagen, VM y consola],
    [```txt docs/adrs/```],
    [Registro de las decisiones de arquitectura (@sec-decisiones)],
    [```txt docs/```],
    [Informes entregados, conjunto de instrucciones de la VM, formato de las exportaciones y trabajo futuro],
    [```txt CONTEXT.md```],
    [Directivas de redacción, de nombres y de estilo del repositorio, y glosario del proyecto],
    [```txt mise.toml```],
    [Versiones de las herramientas y tareas de instalación, compilación y comprobación (@sec-replicacion)],
    hl,
  )
}) <tabla-repositorio>

== Firmware <sec-firmware>

El firmware es un único sketch de Arduino para los dos modelos de placa. El archivo ```txt firmware.ino``` solo crea la aplicación y la atiende desde `loop()`; el resto del código está en ```txt src/```, agrupado en carpetas por responsabilidad (@tabla-modulos). Cada módulo es un par de archivos `.h` y `.cpp` con el nombre de su clase principal, y las funciones de cada uno se listan en el @apendice-firmware.

#figure(caption: [Carpetas del firmware, dentro de ```txt firmware/```.], {
  set par(justify: false)
  tabla(
    columns: (auto, 1.1fr, 1.6fr),
    align: (left, left, left),
    hl,
    table.header([*Carpeta*], [*Módulos*], [*Responsabilidad*]),
    hl,
    [```txt src/application/```],
    [`node_application`, `node_services`, `console_commands`, `radio_command`, `node_events`],
    [Arranque y bucle principal, conexión entre los servicios, decisión de qué trama sale cuando el transmisor queda libre y comandos de la consola],
    [```txt src/services/```],
    [`presence_service`, `status_service`, `echo_service`, `test_run_service`, `transfer_service`, `activation_controller`],
    [Comportamiento del nodo en la red: #msg("HELLO"), pedido de estado, eco, corridas, transferencia de imágenes y activación],
    [```txt src/transfer/```],
    [`image_reception`, `burst_scheduler`],
    [Recepción en curso de una imagen, con el armado de sus reportes, y ráfagas de la imagen disponible],
    [```txt src/image/```],
    [`image_format.h`, `image_verifier`],
    [Formato de la imagen y verificación de su firma y de su programa],
    [```txt src/vm/```],
    [`virtual_machine`, `pin_port.h`],
    [Micro VM: validación del programa, ejecución en bloques, fallas y pines],
    [```txt src/messages/```],
    [Un módulo por tipo de mensaje],
    [Codificación y validación del cuerpo de cada mensaje],
    [```txt src/network/```],
    [`frame`, `node_identity`, `duplicate_filter`, `neighbor_table`, `transmit_queue`],
    [Trama con su etiqueta HMAC, identidad del nodo, descarte de repetidos, tabla de vecinos y cola de transmisión],
    [```txt src/radio/```],
    [`radio_link`, `radio_settings.h`, `time_on_air`],
    [Transceptor LoRa, parámetros de radio y cálculo del tiempo de aire],
    [```txt src/board/```],
    [`board_support.h`, `heltec_v2`, `heltec_v4_3`, `board_pin_port`],
    [Lo que cambia de un modelo de placa a otro: alimentación, etapa de RF, pines y potencia],
    [```txt src/console/```],
    [`console`, `event_sink`, `serial_transport`, `wireless_transport`, `argument_reader`],
    [Consola por serie y por WebSocket, eventos en JSON y lectura de los argumentos de los comandos],
    [```txt src/display/```],
    [`debug_display`],
    [Texto de estado y de depuración en el OLED],
    [```txt src/timing/```\ ```txt src/encoding/```],
    [`millisecond_clock.h`, `transmission_span.h`, `hex_codec`, `byte_order.h`],
    [Utilidades de tiempo y de codificación],
    [```txt src/protocol/```],
    [`protocol_contract.h`],
    [Constantes del protocolo, generadas desde el contrato],
    [```txt tests/```],
    [Un archivo por módulo],
    [Pruebas que se ejecutan en la computadora, con una red simulada en lugar de las radios],
    hl,
  )
}) <tabla-modulos>

Todo el firmware se ejecuta en el bucle principal de Arduino, en el orden fijo de la @fig-bucle: primero la radio, después la cola de transmisión, la consola, los servicios con sus temporizadores y por último el OLED. Ninguna función espera con el procesador ocupado. Las dos operaciones largas son el envío de un cuadro al OLED, de unos 30 ms, que por eso se hace al final y nunca con la radio ocupada, y la verificación de la firma, que ocurre una vez por imagen. La VM sigue la misma regla, porque ejecuta el programa en bloques de 64 instrucciones por pasada. La única tarea adicional es la del servidor HTTP del core, que solo mueve líneas de la consola entre el WebSocket y el bucle.

#figure(
  caption: [Bucle principal del firmware, en ```txt firmware/src/application/node_application.cpp```.],
  [
    ```cpp
    void NodeApplication::poll() {
      const uint32_t now = millis();
      serviceRadio(now);
      serviceTransmitter(now);
      serviceConsole(now);
      serviceWirelessChange();
      services_.poll(now);
      if (isDisplayRedrawAllowed(now)) {
        display_.poll(now);
      }
    }
    ```
  ],
) <fig-bucle>

Las reglas que implementan estos módulos se describen en la @sec-protocolo, para la trama, los mensajes y el comportamiento de la red, y en la @sec-vm, para la micro VM.

== Panel de control <sec-panel>

El panel de control es una aplicación web de una sola página, escrita en TypeScript con Svelte 5 @svelte para la interfaz y Tailwind CSS 4 @tailwind para los estilos, y compilada con Vite+ @viteplus. Se publica como archivos estáticos, sin código del lado del servidor, y se instala como PWA, de modo que abre aunque la computadora esté asociada al punto de acceso de un nodo y sin Internet. Requiere un navegador basado en Chromium, porque es el que ofrece el acceso al puerto serie.

Con cada nodo intercambia líneas de texto por la consola, que son comandos hacia el nodo y eventos en JSON desde el nodo; el panel nunca interviene en la comunicación por LoRa. Las líneas viajan por el puerto serie USB, con Web Serial @webserial, o por un WebSocket contra el punto de acceso WiFi del nodo (@sec-replicacion), y el protocolo es el mismo por los dos transportes. El panel valida cada evento contra el contrato de la consola, escrito como esquemas de Zod @zod, y todo lo que muestra lo deriva de esos eventos. Admite varios nodos conectados a la vez, cada uno por su transporte.

Sus capacidades son las de los casos de uso de la @sec-procesos. Arriba muestra los nodos conectados, el grafo de conexiones de la red y el detalle del nodo elegido, y debajo las reparte en cinco pestañas, cuyas capturas están en la @sec-capturas. En Red se ajustan los parámetros de radio y se piden el estado de la red y los ecos. En Programa se escribe un programa, se lo ensambla y se compara su ejecución en el intérprete de referencia con lo que informa el nodo. En Actualización se firma, se carga, se activa y se revierte una imagen, y se obtienen las métricas de cada actualización. En Mediciones están las pruebas de radio y la exportación, y en Flujo de eventos, las líneas de todos los nodos y el envío de comandos sueltos.

== Reconstrucción del proyecto <sec-replicacion>

Para reconstruir el sistema hacen falta dos o más placas Heltec WiFi LoRa 32 V2 o V4.3 con su antena, un cable USB de datos por placa y una computadora con un navegador basado en Chromium, versión 154 o posterior. El hardware no requiere armado, porque todo está integrado en la placa (@sec-hardware). La antena tiene que estar conectada antes de alimentar la placa, ya que transmitir sin ella puede dañar el transceptor.

// The subsections of this section stay out of the table of contents.
#set heading(outlined: false)

=== Firmware con el IDE de Arduino

El firmware se compila con el IDE de Arduino 2.3 a partir de la carpeta ```txt firmware/```, con estos pasos:

+ En las preferencias del IDE se agrega la dirección ```txt https://espressif.github.io/arduino-esp32/package_esp32_index.json``` como gestor adicional de placas, y desde el gestor de placas se instala el manejador «esp32» de Espressif Systems, versión 3.3.12 @espressif_core.
+ Desde el gestor de bibliotecas se instalan RadioLib 7.8.1 @radiolib, ArduinoJson 7.4.3 @arduinojson y U8g2 2.36.19 @u8g2. Son las únicas que hay que instalar. El WiFi, el servidor HTTP con WebSocket, la memoria NVS y libsodium, que verifica las firmas, forman parte del manejador de placas.
+ En el menú de herramientas se elige la placa «Heltec WiFi LoRa 32(V2)» o «Heltec WiFi LoRa 32(V4)» según el modelo. La V4.3 necesita además las opciones de la @tabla-opciones, mientras que la V2 se usa con las opciones por defecto.
+ Se abre ```txt firmware/firmware.ino``` y se carga en cada placa.

#figure(caption: [Opciones del menú de herramientas para la Heltec WiFi LoRa 32(V4).], {
  tabla(
    columns: (auto, auto),
    align: (left, left),
    hl,
    table.header([*Opción*], [*Valor*]),
    hl,
    [USB CDC On Boot],
    [Enabled],
    [USB Mode],
    [Hardware CDC and JTAG],
    [Flash Size],
    [16MB (128Mb)],
    [Partition Scheme],
    [16M Flash (3MB APP/9.9MB FATFS)],
    [Events Run On],
    [Core 0],
    hl,
  )
}) <tabla-opciones>

Las bibliotecas no se copian dentro del repositorio. El archivo ```txt firmware/sketch.yaml``` fija la versión del manejador y de cada biblioteca, y es la única referencia de esas versiones. La consola de un nodo se puede leer sin el panel, con el monitor serie del IDE a 921600 baudios y con «New Line» como fin de línea.

=== Firmware con arduino-cli

Con arduino-cli, cada perfil de ```txt sketch.yaml``` descarga por sí mismo el manejador y las bibliotecas en las versiones fijadas, así que no hay que instalar nada a mano:

#block(breakable: false)[
  ```sh
  arduino-cli compile --profile heltec_v2 firmware
  arduino-cli compile --profile heltec_v4_3 firmware
  arduino-cli upload --profile heltec_v4_3 --port /dev/ttyACM0 firmware
  ```
]

El repositorio fija además las versiones de todas las herramientas en ```txt mise.toml```. Con mise instalado, `mise install` las descarga, `mise run setup` prepara el firmware y el panel y `mise run check` ejecuta todas las comprobaciones: el contrato, el formato, las pruebas del firmware, la compilación para cada placa y las pruebas del panel.

=== Claves

La clave de red del HMAC, la contraseña del punto de acceso y la clave pública del operador se compilan dentro del firmware, con valores por defecto que figuran en ```txt firmware/README.md```. Todos los nodos de una red tienen que compartir la clave de red y la clave pública del operador. Los valores por defecto están en un repositorio público, de modo que solo sirven para el banco de pruebas. Para usar otros se crea el archivo ```txt firmware/build_opt.h```, que el repositorio no versiona, con una opción por línea. El panel genera un par de claves nuevo y muestra la línea que hay que agregar para compilar la clave pública.

=== Punto de acceso WiFi

Cada placa funciona como punto de acceso, como pide la cátedra. Al arrancar levanta una red WPA2 de nombre `J5-<id>`, donde `<id>` es el identificador del nodo, formado por los dos últimos bytes de su dirección MAC, y atiende la consola en un WebSocket en ```txt ws://192.168.4.1/console```. Las placas no se asocian a ninguna otra red ni se comunican entre sí por WiFi. El punto de acceso se apaga y se enciende desde la consola, con #cmd("wifi off") y #cmd("wifi on").

=== Panel de control

El panel está publicado en #link("https://j5-lora-ota.finisterre.app") y no necesita instalación. Para conectarse por USB se elige el puerto de la placa desde el botón «USB»; para conectarse por WiFi, la computadora se asocia antes a la red del nodo y el navegador pide una vez el permiso de acceso a la red local. Si se abre el panel una vez con Internet, o se lo instala como aplicación, sigue disponible sin conexión.

Para compilarlo y publicarlo desde las fuentes se usan los comandos de Vite+, desde la carpeta ```txt control/```:

#block(breakable: false)[
  ```sh
  vp install        # instala las dependencias
  vp dev            # servidor de desarrollo en http://localhost:5173
  vp build          # compila la versión de producción en dist/
  vp test           # ejecuta las pruebas
  vp check          # revisa formato, lint y tipos
  vp run deploy     # compila y publica en Cloudflare
  ```
]

Las dependencias del panel quedan fijadas en ```txt control/package.json``` y ```txt control/pnpm-lock.yaml```.

#set heading(outlined: true)

== Casos de uso

=== Actualización de un programa <sec-caso-de-uso>

El caso de uso recorre la función central del proyecto, que en la @fig-funciones abarca la transferencia, la activación y la micro VM. El operador tiene el panel conectado al nodo A, que por eso es el nodo origen, y el nodo B es un vecino de A sin computadora. Los mensajes que intercambian son los de la @fig-secuencia, y la @tabla-caso-de-uso indica qué software y qué hardware intervienen en cada uno de sus pasos.

#figure(caption: [Software y hardware que intervienen en cada paso de la @fig-secuencia.], {
  set par(justify: false)
  tabla(
    columns: (auto, 1.2fr, 1.4fr, 1fr),
    align: (left, left, left, left),
    hl,
    table.header([*Paso*], [*Qué ocurre*], [*Software*], [*Hardware*]),
    hl,
    [#paso(1)],
    [El panel ensambla el programa, arma la imagen con la versión y la firma con la clave privada del operador],
    [Panel: ensamblador y firma de la imagen, con la API criptográfica del navegador],
    [Computadora],
    [#paso(2)],
    [La imagen viaja al nodo como una línea de la consola],
    [Panel: transporte por serie o por WebSocket. Firmware: `Console` y `console_commands`],
    [USB o WiFi del nodo A],
    [#paso(3)],
    [El nodo revisa el formato, la firma y el programa, y la imagen pasa a ser su versión disponible],
    [`ImageVerifier`, con libsodium, y `TransferService`],
    [MCU del nodo A],
    [#paso(4)],
    [A anuncia la versión en un #msg("HELLO") y envía todos los fragmentos en una ráfaga],
    [`PresenceService`, `BurstScheduler`, `TransmitQueue` y `RadioLink`, con RadioLib],
    [Transceptor LoRa y antena],
    [#paso(5)],
    [B ubica cada fragmento, detecta el que falta al terminar la ráfaga y lo pide; A lo envía de nuevo],
    [`ImageReception` y `TransferService` en B; `BurstScheduler` en A],
    [Transceptores de A y de B],
    [#paso(6)],
    [B completa la imagen, la verifica y anuncia la versión como disponible],
    [`ImageVerifier` y `PresenceService`],
    [MCU y transceptor de B],
    [#paso(7)],
    [El panel ve que todos los nodos tienen la versión y habilita la orden, que el operador envía a A],
    [Panel: grafo de conexiones y orden de activación. Firmware: `ActivationController` y `VirtualMachine`],
    [USB o WiFi del nodo A],
    [#paso(8)],
    [B escucha que un vecino ya ejecuta la versión que tiene disponible y la activa],
    [`ActivationController` y `VirtualMachine`],
    [Transceptores; pines de la VM],
    [#paso(9)],
    [El panel registra que todos los nodos ejecutan la versión nueva y calcula el tiempo de convergencia (M1)],
    [Panel: métricas de la actualización],
    [Computadora],
    hl,
  )
}) <tabla-caso-de-uso>

Con más de dos nodos, la secuencia se repite en cada enlace.

=== Desarrollo de un programa para la micro VM <sec-desarrollo-vm>

Este caso de uso recorre la escritura y la prueba de un programa en la pestaña Programa del panel, antes de distribuirlo como indica la @sec-caso-de-uso. Las características de la micro VM están en la @sec-vm y sus instrucciones, en el @apendice-instrucciones.

El programa de la @fig-programa-vm suma los enteros de 1 a 5, muestra el resultado y hace parpadear tres veces el LED de la placa (pin 0 de la VM).

#figure(
  caption: [Programa de ejemplo en el lenguaje ensamblador de la micro VM.],
  [
    ```txt
    ;; Suma de 1 a 5 y tres parpadeos del LED
            LOAD R1, 0          ;; acumulador
            LOAD R2, 5          ;; contador de la suma
    sum:    ADDR R1, R2         ;; R1 = R1 + R2
            SUBI R2, 1
            JNZ R2, sum
            PRINT R1            ;; muestra 15 (0x0000000F)

            LOAD R3, 1          ;; valor distinto de 0: salida y nivel ALTO
            LOAD R4, 0          ;; número de pin 0 y nivel BAJO
            PINM R3, R4         ;; pin 0 como salida
            LOAD R2, 3          ;; cantidad de parpadeos
    blink:  PINW R3, R4         ;; pin 0 en ALTO
            SLEEP 500
            PINW R4, R4         ;; pin 0 en BAJO
            SLEEP 500
            SUBI R2, 1
            JNZ R2, blink
            HALT
    ```
  ],
) <fig-programa-vm>

Los registros conservan su valor cuando el programa vuelve a empezar, por lo que el código inicializa todos los que utiliza. Los pines, en cambio, quedan sin configurar en cada arranque, y por eso `PINM` forma parte del programa. La @tabla-desarrollo-vm indica los pasos del caso de uso.

#figure(caption: [Pasos del desarrollo de un programa y componentes que intervienen.], {
  set par(justify: false)
  tabla(
    columns: (auto, 1.7fr, 1.2fr, 1fr),
    align: (left, left, left, left),
    hl,
    table.header([*Paso*], [*Qué ocurre*], [*Software*], [*Hardware*]),
    hl,
    [1],
    [El operador escribe el programa en el editor, con una instrucción por línea y etiquetas como destino de los saltos],
    [Panel: editor de la pestaña Programa],
    [Computadora],
    [2],
    [El panel ensambla el texto a bytecode y valida el programa completo. Ante un defecto (opcode o registro inválido, instrucción truncada o destino de salto inválido), lo rechaza e indica la dirección],
    [Panel: ensamblador y validación],
    [Computadora],
    [3],
    [El operador ejecuta el programa, completo o paso a paso, y revisa los registros, las salidas y los pines],
    [Panel: intérprete de referencia],
    [Computadora],
    [4],
    [El programa se firma, se carga, se distribuye y se activa según la @sec-caso-de-uso. Cada nodo vuelve a validarlo antes de aceptarlo],
    [Panel y firmware: `ImageVerifier`, `TransferService` y `ActivationController`],
    [Computadora, nodos y radio LoRa],
    [5],
    [Cada nodo ejecuta el programa en bloques de 64 instrucciones, intercalados con la atención de la radio],
    [Firmware: `VirtualMachine` y `BoardPinPort`],
    [MCU y LED de cada nodo],
    hl,
  )
}) <tabla-desarrollo-vm>

El programa ocupa 75 bytes de los 1024 disponibles. En cada ejecución, el nodo muestra #linebreak(justify: true) `VM: R1 - 0x0000000F` y el LED parpadea con un período de 1 s. Al llegar a `HALT`, el programa se detiene y vuelve a arrancar a los 10 s.
