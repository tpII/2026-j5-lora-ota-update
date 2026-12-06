#import "text_styles.typ": cmd, msg

// A file opens a section of the table: its name goes in the first column and its content in
// the second, and the functions of the file follow. One line closes a section and another opens
// the next one, so two sections meet at a double line.
#let archivo(nombre, contenido) = (archivo: nombre, contenido: contenido)

#let funciones(..filas) = {
  set text(size: 8pt)
  set par(justify: false)
  let linea = table.hline(stroke: 0.5pt)
  // Rows alternate between white and a light grey; the row of a file is always white.
  let fondo(fila) = if calc.odd(fila) { luma(244) } else { none }
  let celdas = ()
  let primero = true
  let cantidad = 0
  for fila in filas.pos() {
    if type(fila) != dictionary {
      celdas.push(table.cell(fill: fondo(calc.quo(cantidad, 2)), fila))
      cantidad += 1
      continue
    }
    if not primero {
      celdas += (linea, table.cell(colspan: 2, inset: 0pt, v(1.5pt)), linea)
    }
    primero = false
    cantidad = 2
    celdas.push(strong(fila.archivo.split(", ").map(nombre => raw(nombre, lang: "txt")).join([,\ ])))
    celdas.push(fila.contenido)
  }
  table(
    columns: (auto, 1fr),
    align: (left, left),
    stroke: none,
    inset: (x: 4pt, y: 3pt),
    table.hline(),
    table.header([*Función*], [*Objetivo*]),
    table.hline(),
    ..celdas,
    table.hline(),
  )
}

== Punto de entrada y configuración: ```txt firmware.ino```, ```txt src/configuration.h``` y ```txt src/protocol/```

El sketch de Arduino crea el nodo y lo atiende desde el bucle principal. Las claves compiladas y el contrato del protocolo fijan los valores que comparte todo el firmware.

#funciones(
  archivo("firmware.ino", [Sketch de Arduino: crea la única instancia de `NodeApplication`]),
  [`setup()`], [Inicia el nodo con `NodeApplication::begin()`],
  [`loop()`], [Ejecuta una pasada del bucle principal con `NodeApplication::poll()`],

  archivo("sketch.yaml", [Perfiles de compilación de arduino-cli, uno por modelo de placa, con las versiones del core esp32 y de las bibliotecas. No contiene funciones.]),

  archivo("src/configuration.h", [Claves compiladas en el firmware (`J5_NETWORK_KEY`, `J5_ACCESS_POINT_PASSWORD` y `J5_OPERATOR_PUBLIC_KEY`, que se reemplazan desde `build_opt.h`) y la constante `FIRMWARE_VERSION`. No declara funciones.]),

  archivo("src/protocol/protocol_contract.h", [Contrato del protocolo, generado por `tools/generate_protocol_sources.mjs` desde `firmware/protocol/contract.json`; no se edita a mano. Contiene los tamaños y los desplazamientos de la trama, de los cuerpos y de la imagen, los códigos de los mensajes, los rangos y los valores por defecto de los parámetros de radio, los plazos, la tabla de cada modelo de placa (`BOARD_MODEL_DESCRIPTIONS`), la codificación de las instrucciones de la VM (`INSTRUCTION_ENCODINGS`), la tabla de comandos de la consola (`CONSOLE_COMMANDS`) y las enumeraciones de los vocabularios de los eventos.]),
  [`consoleEventName()`, `messageTypeName()`, \ `boardModelName()`, `vmFaultName()`], [Devuelven el nombre con que la consola escribe un valor de una enumeración; el contrato genera una función equivalente por cada vocabulario],
  [`isKnownMessageType()`, `isKnownBoardModel()`, \ `isKnownVmFault()`], [Indican si un código recibido corresponde a un valor del contrato],
  [`describeBoardModel()`], [Devuelve la fila de un modelo de placa: potencias de transmisión, ganancia de la etapa de RF, presencia del LNA y GPIO de cada pin de la VM],
  [`isTransmitPowerReachable()`], [Indica si un modelo de placa entrega una potencia de transmisión dada],
  [`transceiverPowerFor()`], [Devuelve el ajuste del transceptor que produce una potencia de transmisión, descontada la ganancia de la etapa de RF],
  [`hasLowNoiseAmplifier()`], [Indica si el modelo de placa tiene el LNA que controla el parámetro `lna`],
  [`imageFormatDefectDetail()`], [Devuelve el texto que explica un defecto de formato de una imagen],
  [`operandFormLength()`], [Devuelve el largo en bytes de una instrucción de la VM según la forma de sus operandos],
  [`preconditionFlag()`], [Devuelve el bit que representa una precondición en las formas de los comandos],
  [`isNeighborExpired()`], [Indica si un vecino venció por el tiempo transcurrido desde su última trama],
  [`echoLossDeadlineMillis()`, \ `runReceptionDeadlineMillis()`], [Calculan los plazos de los eventos `echo_lost` y `run_end` a partir del tiempo de aire de la trama],
)

== Aplicación: ```txt src/application/```

Reúne el hardware del nodo con los servicios que no dependen de él: el bucle principal, la política que decide qué trama sale y qué se hace con cada trama recibida, los comandos de la consola y los eventos propios del nodo.

#funciones(
  archivo("node_application.h, node_application.cpp", [Clase `NodeApplication`: el hardware del nodo y el bucle principal, que lee el reloj una vez por pasada. Implementa `CommandTarget` para los comandos que involucran al hardware.]),
  [`NodeApplication::begin()`], [Inicia la placa, la consola, el OLED, la identidad del nodo, la radio, el WiFi y los servicios; después emite los eventos `boot`, `radio` y `wifi`],
  [`NodeApplication::poll()`], [Ejecuta una pasada del bucle principal: atiende la radio, el transmisor, la consola, el WiFi, los temporizadores de los servicios y el OLED],
  [`NodeApplication::serviceRadio()`], [Entrega a `NodeServices` la trama recibida o el fin de la transmisión que informa la radio],
  [`NodeApplication::serviceTransmitter()`], [Aplica el cambio de parámetros de radio que esperaba y transmite la trama siguiente cuando el transmisor está libre],
  [`NodeApplication::serviceConsole()`], [Ejecuta hasta dos líneas de comando por pasada, para que la consola no demore a la radio],
  [`NodeApplication::serviceWirelessChange()`], [Emite el evento `wifi` cuando cambia el punto de acceso o la cantidad de clientes conectados],
  [`NodeApplication::isDisplayRedrawAllowed()`], [Indica si el OLED puede redibujarse sin demorar una transmisión, un eco o una ráfaga],
  [`isRadioStarted()`, `requestedRadioSettings()`], [Informan a los comandos si la radio arrancó y de qué parámetros de radio parte un cambio],
  [`NodeApplication::reportStatus()`], [Emite el estado completo del nodo: `status`, `radio`, `wifi`, `presence`, `vm`, `transfer` y un evento `neighbor` por vecino],
  [`reportRadio()`, `reportWireless()`], [Emiten los eventos `radio` y `wifi` con el estado actual],
  [`NodeApplication::requestRadioSettings()`], [Pide a la radio un cambio de parámetros e informa el resultado si se aplicó de inmediato],
  [`NodeApplication::setWirelessEnabled()`], [Enciende o apaga el punto de acceso WiFi a pedido del operador],
  [`reportSettingsChange()`, \ `reportReceptionFailure()`], [Emiten el evento `error` cuando falla un cambio de parámetros de radio o la vuelta a la recepción],
  [`NodeApplication::updateStatusLine()`], [Arma la fila de estado del OLED: identificador, modelo de placa, SF, BW y potencia de transmisión],

  archivo("node_services.h, node_services.cpp", [Clase `NodeServices`: la tabla de vecinos, la cola de transmisión y los servicios de presencia, eco, pedido de estado, corridas, transferencia y activación, conectados entre sí, con la política que los cruza]),
  [`NodeServices::begin()`], [Inicia cada servicio, los conecta entre sí e indica si la clave pública del operador es válida],
  [`nodeId()`, `model()`], [Devuelven el identificador del nodo y su modelo de placa],
  [`NodeServices::isSuspended()`], [Indica si el nodo retiene los #msg("HELLO"), los fragmentos, los reportes y los pedidos y las respuestas de estado, por una corrida o por una suspensión del operador],
  [`NodeServices::isHelloDue()`], [Indica si corresponde enviar el #msg("HELLO") inmediato o el periódico],
  [`NodeServices::announcedState()`], [Devuelve lo que anuncia el #msg("HELLO") propio: la versión activa y la versión disponible],
  [`NodeServices::nodeState()`], [Devuelve el estado del nodo que lleva una respuesta de estado, sin sus vecinos],
  [`NodeServices::nextFrame()`], [Encola la trama que corresponde cuando el transmisor está libre (#msg("TEST"), #msg("HELLO"), reporte o fragmento, pedido o respuesta de estado, en ese orden) y devuelve la que sale a continuación],
  [`recordTransmitStart()`, \ `recordTransmitFailure()`, `recordTransmitEnd()`], [Avisan a la cola de transmisión que la radio empezó, rechazó o terminó la trama],
  [`NodeServices::poll()`], [Atiende los temporizadores de los servicios: plazos del eco y del pedido de estado, fin de las corridas, vencimiento de la suspensión y un bloque de instrucciones del programa de la VM],
  [`NodeServices::requestEcho()`], [Encola un pedido de eco a otro nodo],
  [`NodeServices::requestStatus()`], [Encola un pedido de estado a todos los nodos o a un nodo a través de una ruta],
  [`NodeServices::receive()`], [Controla cada trama recibida en el orden del protocolo, registra a su origen como vecino y entrega el cuerpo decodificado al servicio de su tipo],
  [`NodeServices::receivedCount()`], [Devuelve la cantidad de tramas válidas recibidas desde el arranque],
  [`NodeServices::enqueueMessage()`], [Arma una trama con el identificador del nodo y un número de secuencia nuevo y la encola con su dueño],

  archivo("console_commands.h, console_commands.cpp", [Comandos de la consola: la interfaz `CommandTarget` (lo que los comandos le piden al hardware del nodo), la estructura `CommandContext`, la clase `CommandInvocation` (los argumentos y los errores de una línea) y la función de cada acción de la tabla `CONSOLE_COMMANDS`]),
  [`executeCommandLine()`], [Ejecuta una línea de la consola: busca el comando, elige su forma, revisa las precondiciones y llama a la función de su acción, o emite el error que corresponde],
  [`CommandInvocation::readUnsigned()`], [Lee un argumento numérico y rechaza con `usage` u `out_of_range` el que no es un número o cae fuera de su rango],
  [`CommandInvocation::readRegisterValue()`], [Lee un argumento como valor de un registro de la VM],
  [`CommandInvocation::rejectUsage()`, `reject()`], [Emiten el evento `error` del comando con su motivo y su detalle],
  [`node()`, `services()`, `events()`, `nowMillis()`, \ `argumentCount()`, `argument()`], [Dan acceso al nodo, a los servicios, al flujo de eventos, a la lectura del reloj y a los argumentos de la línea],
  [`listCommands()`], [Escribe el uso de cada comando de la tabla (#cmd("help"))],
  [`reportStatus()`], [Pide al nodo su estado completo (#cmd("status"))],
  [`requestEcho()`], [Valida el destino y el tamaño y pide un eco a otro nodo (#cmd("echo"))],
  [`requestStatus()`], [Valida el nodo y la ruta y envía un pedido de estado (#cmd("status_request"))],
  [`startRun()`, `stopRun()`], [Inician una corrida del emisor con su cantidad, su tamaño y su intervalo, o la detienen (#cmd("run"))],
  [`enableWireless()`, `disableWireless()`], [Encienden y apagan el punto de acceso WiFi (#cmd("wifi on") y #cmd("wifi off"))],
  [`resendLastFrame()`], [Vuelve a encolar la última trama enviada (#cmd("resend"))],
  [`holdPresence()`, `releasePresence()`], [Suspenden los #msg("HELLO") por una cantidad de segundos y los reanudan (#cmd("presence off") y #cmd("presence on"))],
  [`loadRegisters()`], [Carga los registros de la VM con los valores de la línea (#cmd("load_registers"))],
  [`loadImage()`], [Entrega a la transferencia la imagen que carga el operador (#cmd("load_image"))],
  [`activateAvailableVersion()`], [Activa la versión disponible si coincide con la pedida y es más nueva que la versión activa (#cmd("activate"))],
  [`changeFragmentSize()`], [Cambia el tamaño de los fragmentos e informa el estado de la transferencia (#cmd("fragment_size"))],
  [`reportProgram()`], [Pide el evento `program` con el programa activo (#cmd("program"))],
  [`handlerOf()`], [Devuelve la función que ejecuta cada acción de la tabla de comandos],
  [`findCommand()`, `selectForm()`], [Buscan el comando por su nombre y la forma que coincide con los argumentos de la línea],
  [`findUnmetPrecondition()`], [Devuelve la primera precondición de la forma que el nodo no cumple],

  archivo("radio_command.h, radio_command.cpp", [Comando #cmd("radio"): sus tres formas y la lectura de cada par clave y valor, con el detalle de sus errores; la enumeración `SettingUpdate` es el resultado de cada par]),
  [`updateRadioSetting()`], [Aplica un par clave y valor a los parámetros de radio de un modelo de placa o, si el valor no sirve, describe los valores aceptados],
  [`settingUpdateReason()`], [Devuelve el motivo del evento `error` que corresponde a un par rechazado],
  [`reportRadio()`], [Informa los parámetros de radio (#cmd("radio") sin argumentos)],
  [`resetRadio()`], [Vuelve a los parámetros de radio por defecto (#cmd("radio reset"))],
  [`changeRadio()`], [Valida todos los pares sobre una copia antes de aplicar alguno, para que un par inválido no cambie nada],

  archivo("node_events.h, node_events.cpp", [Eventos del nodo que no son de ningún servicio, la estructura `NodeCounters` con los contadores del evento `status` y la clase `TransmissionEventWriter`]),
  [`writeBootEvent()`], [Emite `boot` con el identificador, el modelo de placa, la época y las versiones del firmware y del protocolo],
  [`writeStatusEvent()`], [Emite `status` con los contadores del nodo],
  [`writeRadioEvent()`], [Emite `radio` con los parámetros de radio y el ajuste del transceptor],
  [`writeWifiEvent()`], [Emite `wifi` con el estado del punto de acceso y la cantidad de clientes],
  [`writeTransmissionEvent()`], [Emite `tx` por cada trama propia que termina su transmisión, con su tiempo de aire medido y calculado],
  [`writeDropEvent()`], [Emite `drop` con el motivo por el que se descarta una trama recibida],
  [`writeDuplicateEvent()`], [Emite `duplicate` por una trama repetida],
  [`writeIdConflictEvent()`], [Emite `id_conflict` cuando llega una trama cuyo origen es el identificador del propio nodo],
  [`TransmissionEventWriter::begin()`, \ `recordTransmission()`], [Reciben el flujo de eventos y escriben el evento `tx` de cada transmisión que termina, antes de que la escuche su dueño],
)

== Placa: ```txt src/board/```

Aísla lo que cambia entre la V2 y la V4.3: la alimentación, la etapa de RF, el transceptor con sus pines y el USB de la consola. El modelo de placa se elige al compilar.

#funciones(
  archivo("board_support.h", [Clase `BoardSupport`: el modelo de placa y la alimentación del OLED y de la etapa de RF. Define `J5_BOARD_HELTEC_V2` o `J5_BOARD_HELTEC_V4_3` según la placa elegida para compilar.]),
  [`BoardSupport::begin()`], [Alimenta el OLED y la etapa de RF; en la V4.3 comprueba además que la etapa de RF sea un KCT8103L],
  [`model()`, `modelName()`], [Devuelven el modelo de placa y su nombre],
  [`BoardSupport::isFrontEndVerified()`], [Indica si la etapa de RF de la V4.3 respondió como un KCT8103L; en la V2 siempre es verdadero],
  [`configureConsoleSerial()`], [Adapta el puerto serie de la consola al USB de la placa: en la V4.3 evita que las escrituras esperen cuando ninguna computadora lee el puerto],

  archivo("board_radio.h", [Transceptor LoRa de cada modelo de placa para `RadioLink`: el tipo `BoardTransceiver` (SX1276 en la V2 y SX1262 en la V4.3) y la frecuencia del bus SPI]),
  [`boardTransceiver()`], [Devuelve el objeto de RadioLib que maneja el transceptor de la placa],
  [`beginBoardTransceiver()`], [Inicia el bus SPI y el transceptor con los parámetros de radio, con la secuencia que requiere cada modelo de placa],
  [`configureBoardLowNoiseAmplifier()`], [Intercala el LNA de la etapa de RF en la recepción o lo saltea; no hace nada en la V2],
  [`correctBoardRssi()`], [Corrige el RSSI de una trama recibida según cómo lo calcula RadioLib en el transceptor de la placa],

  archivo("heltec_v2.cpp, heltec_v4_3.cpp", [Implementación de `board_support.h` y `board_radio.h` para cada modelo de placa, con sus pines y sus constantes; cada archivo se compila solo para su placa y no agrega funciones]),

  archivo("board_pin_port.h, board_pin_port.cpp", [Clase `BoardPinPort`: implementación de `PinPort` sobre el core de Arduino para los pines GPIO que maneja la VM]),
  [`BoardPinPort::configure()`], [Deja un pin como entrada sin pull o como salida],
  [`BoardPinPort::read()`, `write()`], [Leen y escriben el nivel de un pin],
  [`BoardPinPort::release()`], [Devuelve el pin al estado que tiene después de un reinicio: entrada sin pull],
)

== Radio: ```txt src/radio/```

Maneja el transceptor LoRa sin que RadioLib salga del módulo: cambia los parámetros de radio en caliente, transmite y recibe con marcas de tiempo y calcula el tiempo de aire.

#funciones(
  archivo("radio_link.h, radio_link.cpp", [Clase `RadioLink`: dueña del transceptor, semidúplex y en recepción continua salvo mientras transmite. Los tipos `RadioEvent`, `RadioStatus`, `TransmitStatus`, `TransmitResult`, `TransmitEnd` y `SettingsResult` informan el resultado de cada operación.]),
  [`RadioLink::begin()`], [Inicia el transceptor con los parámetros de radio y lo deja en recepción],
  [`RadioLink::requestSettings()`], [Aplica un cambio de parámetros de radio o, si hay una transmisión en curso, lo guarda hasta que termine],
  [`RadioLink::applyDeferredSettings()`], [Aplica el cambio que esperaba el fin de la transmisión],
  [`RadioLink::applySettings()`], [Ajusta el transceptor con los parámetros nuevos y, si alguno falla, vuelve a los anteriores],
  [`settings()`, `requestedSettings()`, \ `transceiverPower()`], [Devuelven los parámetros de radio que tomó el transceptor, los que esperan aplicarse y el ajuste de potencia del transceptor],
  [`RadioLink::isTransmitting()`], [Indica si hay una transmisión en curso],
  [`RadioLink::startTransmit()`], [Empieza la transmisión de una trama y devuelve su instante de inicio, salvo que una trama recibida espere su lectura],
  [`RadioLink::poll()`], [Atiende la interrupción del transceptor: entrega la trama recibida con su RSSI, su SNR y su marca de tiempo, o el fin de la transmisión con la vuelta a la recepción],
  [`handleRadioInterrupt()`], [Guarda dentro de la interrupción el instante en que ocurrió; el resto del trabajo queda para `poll()`],
  [`configureTransceiver()`], [Ajusta el transceptor parámetro por parámetro y se detiene en el primero que rechaza],

  archivo("received_frame.h", [Estructura `ReceivedFrame`: una trama como la recibió la radio, con su RSSI, su SNR, su error de frecuencia, el resultado del CRC y su marca de tiempo. No declara funciones.]),

  archivo("radio_settings.h", [Estructura `RadioSettings`: frecuencia, modulación, largo del preámbulo, palabra de sincronismo, potencia de transmisión y modo del LNA]),
  [`defaultRadioSettings()`], [Devuelve los parámetros de radio por defecto del contrato],

  archivo("time_on_air.h, time_on_air.cpp", [Tiempo de aire de una trama LoRa]),
  [`computeTimeOnAirMicros()`], [Calcula con la fórmula de Semtech el tiempo de aire, en microsegundos, de una trama de un largo dado con los parámetros de radio dados],
  [`roundUpToMillis()`], [Redondea hacia arriba un tiempo en microsegundos a milisegundos enteros, para los temporizadores],
)

== Red: ```txt src/network/```

Define la trama autenticada y lo que el nodo necesita para enviarla y recibirla: su identidad, el descarte de tramas repetidas, la tabla de vecinos y la cola de transmisión.

#funciones(
  archivo("frame.h, frame.cpp", [Formato de la trama: la estructura `FrameHeader` (tipo, origen, destino, época y secuencia), el resultado `FrameCheck` y la interfaz `SequenceSource`, que numera las tramas del nodo]),
  [`encodeFrame()`], [Escribe la cabecera, el cuerpo y la etiqueta de autenticación de una trama y devuelve su largo],
  [`decodeFrame()`], [Verifica la etiqueta de una trama recibida y la separa en cabecera y cuerpo],
  [`computeTag()`], [Calcula la etiqueta HMAC-SHA256 con la clave de red sobre la versión del protocolo, la cabecera y el cuerpo],
  [`SequenceSource::assignSequence()`], [Asigna la época y la secuencia a una trama nueva],

  archivo("node_identity.h, node_identity.cpp", [Clase `NodeIdentity`: el identificador del nodo, la época guardada en la memoria no volátil y la secuencia. Implementa `SequenceSource`.]),
  [`NodeIdentity::begin()`], [Deriva el identificador de la MAC de fábrica y avanza la época guardada],
  [`nodeId()`, `epoch()`], [Devuelven el identificador del nodo y su época],
  [`NodeIdentity::assignSequence()`], [Asigna la época y la secuencia a una trama nueva; cuando la secuencia da la vuelta, avanza la época],

  archivo("duplicate_filter.h, duplicate_filter.cpp", [Clase `DuplicateFilter`: recuerda, por origen, la época y la secuencia de la última trama aceptada]),
  [`DuplicateFilter::acceptIfNew()`], [Acepta y anota una trama más nueva que la última de su origen; rechaza la repetida y la más vieja],

  archivo("neighbor_table.h, neighbor_table.cpp", [Clase `NeighborTable`: lo que el nodo sabe de cada vecino (estructura `Neighbor`: identificador, versiones que anuncia, RSSI, SNR y cuándo se lo escuchó por última vez); `NeighborList` permite recorrerlos]),
  [`NeighborTable::recordFrame()`], [Anota una trama válida de un vecino: actualiza su RSSI, su SNR y su antigüedad, o lo agrega si es nuevo],
  [`NeighborTable::recordHello()`], [Anota además las versiones que anuncia el #msg("HELLO") de un vecino],
  [`NeighborTable::neighbors()`], [Devuelve los vecinos vigentes, después de quitar los vencidos],
  [`NeighborTable::contains()`], [Indica si un nodo es un vecino vigente],
  [`NeighborList::begin()`, `end()`, `size()`], [Permiten recorrer los vecinos y saber cuántos son],

  archivo("least_recently_heard.h", [Criterio de reemplazo de las tablas de nodos]),
  [`leastRecentlyHeard()`], [Devuelve la entrada que se escuchó hace más tiempo, que es la que se reemplaza cuando una tabla está llena],

  archivo("transmit_queue.h, transmit_queue.cpp", [Clase `TransmitQueue`: las tramas en espera con su dueño (`FrameOwner`), la trama en el aire con sus tiempos (`TransmitTiming`) y la última enviada. `FrameDescription` y `QueuedFrame` describen cada trama; las interfaces `TransmitListener` y `TransmissionRecorder` reciben cómo terminó.]),
  [`setListener()`, `setRecorder()`], [Registran quién escucha las tramas de cada dueño y quién anota todas las transmisiones],
  [`isEmpty()`, `isFull()`], [Indican si la cola está vacía o llena],
  [`TransmitQueue::enqueue()`], [Encola una trama codificada, al final o con prioridad; si la cola está llena, le avisa la falla a su dueño],
  [`hasLastSent()`, `enqueueResend()`], [Indican si hay una última trama enviada y la vuelven a encolar byte por byte],
  [`TransmitQueue::next()`], [Devuelve la trama que sale a continuación],
  [`TransmitQueue::startNext()`], [Pasa la trama siguiente al aire con su instante de inicio y le avisa a su dueño],
  [`TransmitQueue::failNext()`], [Retira la trama que la radio rechazó y le avisa la falla a su dueño],
  [`TransmitQueue::completeInFlight()`], [Cierra la trama en el aire con su instante de fin y avisa primero a quien anota las transmisiones y después al dueño],
  [`TransmitQueue::sentCount()`], [Devuelve la cantidad de tramas enviadas desde el arranque],
  [`TransmitListener::onTransmitStarted()`, \ `onTransmitDone()`, `onTransmitFailed()`], [Reciben el inicio, el fin o la falla de la transmisión de una trama del dueño],
  [`TransmissionRecorder::recordTransmission()`], [Recibe cada transmisión que termina, antes que su dueño],
)

== Mensajes: ```txt src/messages/```

Codifica y decodifica el cuerpo de cada tipo de mensaje, con las reglas de validez del contrato. Cada trama recibida se decodifica una sola vez.

#funciones(
  archivo("hello_message.h, hello_message.cpp", [Cuerpo del #msg("HELLO"): las estructuras `AnnouncedState` (versión activa y versión disponible) y `HelloMessage`]),
  [`encodeHello()`, `decodeHello()`], [Escriben y leen el cuerpo de un #msg("HELLO")\; la lectura rechaza un cuerpo de otro largo],

  archivo("echo_message.h, echo_message.cpp", [Cuerpos de #msg("ECHO_REQUEST") y #msg("ECHO_REPLY") (`EchoRequestMessage` y `EchoReplyMessage`), con ceros hasta el largo que pidió el operador]),
  [`encodeEchoRequest()`, `encodeEchoReply()`], [Escriben el cuerpo de un pedido o de una respuesta de eco con el largo pedido],
  [`decodeEchoRequest()`, `decodeEchoReply()`], [Leen el cuerpo de un pedido o de una respuesta de eco y rechazan el que es más corto que los campos de la respuesta],

  archivo("test_message.h, test_message.cpp", [Cuerpo de #msg("TEST") (`TestMessage`): corrida, índice, cantidad, intervalo y largo]),
  [`encodeTest()`], [Escribe el cuerpo de una trama #msg("TEST") con el largo de la corrida],
  [`decodeTest()`], [Lee el cuerpo de una trama #msg("TEST") y rechaza el que es más corto que sus campos, tiene cantidad 0 o un índice fuera de la corrida],

  archivo("status_message.h, status_message.cpp", [Cuerpos de #msg("STATUS_REQUEST") y #msg("STATUS_REPLY"): la ruta (`StatusRoute`), el pedido de estado (`StatusRequestMessage`), la respuesta de estado (`StatusReplyMessage`) y el estado del nodo que lleva (`NodeState`, con cómo escucha a cada vecino en `HeardNeighbor`)]),
  [`findInRoute()`], [Devuelve la posición de un nodo en la ruta, o el largo de la ruta si no figura en ella],
  [`encodeStatusRequest()`, `encodeStatusReply()`], [Escriben el cuerpo de un pedido o de una respuesta de estado con su ruta],
  [`decodeStatusRequest()`, `decodeStatusReply()`], [Leen el cuerpo de un pedido o de una respuesta de estado y rechazan el que tiene una ruta con nodos repetidos o un largo que no coincide con su contenido],
  [`encodeNodeState()`, `decodeNodeState()`], [Escriben y leen el estado del nodo dentro de la respuesta de estado: modelo de placa, estado de la VM, versiones, tramas transmitidas y vecinos],

  archivo("fragment_message.h, fragment_message.cpp", [Cuerpo de #msg("FRAGMENT") (`FragmentMessage`): versión, índice, cantidad, tamaño, fragmentos que restan y datos]),
  [`fragmentCountFor()`], [Devuelve la cantidad de fragmentos de un tamaño dado que ocupa una imagen],
  [`fragmentFrameLength()`], [Devuelve el largo de la trama completa de un fragmento],
  [`encodeFragment()`], [Escribe la cabecera y los datos de un fragmento],
  [`decodeFragment()`], [Lee un fragmento y aplica las reglas de validez del contrato],

  archivo("report_message.h, report_message.cpp", [Cuerpo de #msg("REPORT") (`ReportMessage`): versión, tamaño y cantidad de fragmentos y mapa de bits de los que faltan]),
  [`reportBitmapSize()`, `reportFrameLength()`], [Devuelven el largo del mapa de bits y el de la trama completa de un reporte],
  [`isFragmentMarked()`, `markFragment()`], [Leen y encienden el bit que marca un fragmento como faltante],
  [`encodeReport()`, `decodeReport()`], [Escriben y leen el cuerpo de un reporte],

  archivo("message_body.h, message_body.cpp", [Estructura `MessageBody`, que guarda el cuerpo decodificado de cualquier tipo, y resultado `BodyCheck`]),
  [`decodeMessageBody()`], [Decodifica el cuerpo de una trama recibida con el códec de su tipo e indica si el tipo es desconocido o el cuerpo es inválido],

  archivo("link_quality.h", [RSSI y SNR como viajan en los cuerpos: el RSSI en dBm enteros con el signo cambiado y el SNR en cuartos de dB]),
  [`encodeRssi()`, `decodeRssi()`], [Convierten un RSSI entre dBm y el byte que viaja en el cuerpo],
  [`encodeSnr()`, `decodeSnr()`], [Convierten un SNR entre dB y el byte que viaja en el cuerpo],
)

== Servicios: ```txt src/services/```

Cada servicio resuelve una función del protocolo sin depender del hardware y emite sus propios eventos: presencia, pedido de estado, eco, corridas, transferencia de imágenes y activación.

#funciones(
  archivo("presence_service.h, presence_service.cpp", [Clase `PresenceService`: el #msg("HELLO") propio (periódico e inmediato), la suspensión que pide el operador y los #msg("HELLO") de los vecinos; emite `hello`, `neighbor` y `presence`. La interfaz `HelloListener` recibe el #msg("HELLO") de cada vecino.]),
  [`PresenceService::begin()`], [Conecta el servicio con la tabla de vecinos y programa el primer #msg("HELLO")],
  [`PresenceService::isHeld()`], [Indica si el operador suspendió los #msg("HELLO")],
  [`requestImmediate()`, `isImmediateRequested()`], [Piden un #msg("HELLO") inmediato e indican si hay uno pedido],
  [`PresenceService::isPeriodicHelloDue()`], [Indica si llegó el momento del #msg("HELLO") periódico],
  [`PresenceService::buildHello()`], [Escribe el cuerpo del #msg("HELLO") propio y programa el siguiente #msg("HELLO") periódico],
  [`PresenceService::onRunsEnded()`], [Reprograma el #msg("HELLO") periódico cuando termina la última corrida],
  [`hold()`, `release()`], [Suspenden los #msg("HELLO") por un tiempo acotado y los reanudan; ambos emiten `presence`],
  [`PresenceService::poll()`], [Termina la suspensión que venció],
  [`reportPresence()`, `reportNeighbors()`], [Emiten el evento `presence` y un evento `neighbor` por cada vecino],
  [`PresenceService::handleHello()`], [Anota el #msg("HELLO") de un vecino en la tabla, emite `hello` y se lo pasa a la transferencia],
  [`HelloListener::onNeighborHello()`], [Recibe el #msg("HELLO") de un vecino después de su evento `hello`],

  archivo("status_service.h, status_service.cpp", [Clase `StatusService`: los pedidos de estado propios con el plazo del pedido a un nodo, los pedidos de otros nodos (que retransmite y responde) y las respuestas de estado que retransmite hacia quien las pidió; emite `status_reply` y `status_lost`. `StatusFrame` es una trama que espera para salir.]),
  [`StatusService::begin()`], [Recibe la tabla de vecinos, el identificador del nodo y el número de su primer pedido],
  [`StatusService::isRequestPending()`], [Indica si un pedido de estado a un nodo espera su respuesta],
  [`StatusService::buildRequest()`], [Escribe el cuerpo de un pedido de estado propio, a todos los nodos o a un nodo a través de una ruta],
  [`StatusService::handleRequest()`], [Atiende un pedido de estado recibido: al pedido a todos los nodos lo responde y lo retransmite después de una espera, con el nodo agregado al final de la ruta; al pedido a un nodo lo responde si es el nodo nombrado o lo retransmite por su ruta],
  [`StatusService::handleReply()`], [Emite `status_reply` si el nodo pidió la respuesta de estado o, si no, la retransmite al nodo anterior de la ruta],
  [`StatusService::takeDueFrame()`], [Entrega la trama cuya espera terminó primero],
  [`StatusService::discardFrames()`], [Descarta las tramas que esperan, como exigen una corrida o una suspensión],
  [`onTransmitStarted()`, `onTransmitFailed()`], [Inician el plazo del pedido a un nodo cuando sale al aire, o lo olvidan si no pudo salir],
  [`StatusService::poll()`], [Emite `status_lost` cuando vence el plazo del pedido a un nodo],
  [`rememberRequest()`], [Recuerda cada pedido a todos los nodos ya atendido, para atenderlo una sola vez],
  [`scheduleFrame()`, `scheduleReply()`], [Reservan un lugar para una trama que sale después de una espera y arman en él la respuesta de estado con los vecinos del nodo],

  archivo("echo_service.h, echo_service.cpp", [Clase `EchoService`: el pedido de eco pendiente con su plazo y las respuestas a los pedidos de otros nodos; emite `echo`, `echo_lost` y `echo_served`]),
  [`EchoService::begin()`], [Conecta el servicio con el flujo de eventos],
  [`EchoService::isPending()`], [Indica si un pedido de eco espera su respuesta],
  [`EchoService::buildRequest()`], [Escribe el cuerpo de un pedido de eco a un nodo y lo deja pendiente],
  [`EchoService::buildReply()`], [Escribe el cuerpo de la respuesta a un pedido de otro nodo, con el RSSI y el SNR con que llegó el pedido],
  [`EchoService::onTransmitStarted()`], [Inicia el plazo del pedido cuando sale al aire; por una respuesta, emite `echo_served`],
  [`EchoService::onTransmitFailed()`], [Olvida el pedido o la respuesta que no pudo salir],
  [`EchoService::handleReply()`], [Emite `echo` cuando llega la respuesta al pedido pendiente],
  [`EchoService::poll()`], [Emite `echo_lost` cuando vence el plazo del pedido pendiente],

  archivo("test_run_service.h, test_run_service.cpp", [Clase `TestRunService`: las corridas del emisor (tramas #msg("TEST") numeradas que salen de a una) y las del receptor (estadísticas de cada corrida que escucha); emite `run_start`, `run_done`, `test_rx` y `run_end`. La interfaz `TestRunListener` recibe el fin de la última corrida.]),
  [`TestRunService::begin()`], [Conecta el servicio con el flujo de eventos y con quien escucha el fin de las corridas],
  [`isActive()`, `isSending()`], [Indican si hay alguna corrida en curso y si el nodo es el emisor de una],
  [`TestRunService::startSending()`], [Inicia una corrida del emisor con su cantidad, su tamaño y su intervalo y emite `run_start`],
  [`TestRunService::requestStop()`], [Pide el fin de la corrida en cuanto ninguna trama suya esté en el aire],
  [`TestRunService::isFrameDue()`], [Indica si corresponde enviar la trama siguiente de la corrida],
  [`TestRunService::buildNextFrame()`], [Escribe el cuerpo de la trama #msg("TEST") siguiente],
  [`onTransmitStarted()`, `onTransmitDone()`, \ `onTransmitFailed()`], [Anotan los tiempos de cada trama; la última trama de la corrida o una que no sale la terminan],
  [`TestRunService::handleTestFrame()`], [Emite `test_rx` y actualiza las estadísticas de la corrida de un vecino, que abre con su primera trama y cierra con `run_end` en la última],
  [`TestRunService::poll()`], [Termina las corridas del receptor que esperaron demasiado una trama y la del emisor que se detuvo o falló],
  [`TestRunListener::onRunsEnded()`], [Recibe el aviso de que terminó la última corrida en curso],

  archivo("transfer_service.h, transfer_service.cpp", [Clase `TransferService`: la imagen disponible, la recepción en curso, las ráfagas y los reportes dirigidos al nodo; emite `transfer`, `image`, `image_rejected`, `fragment_rx`, `burst_start`, `burst_done`, `report_sent` y `report_received`. Con la interfaz `TransferListener` le pide la versión activa al resto del nodo y le avisa los cambios; `ImageLoad` es el resultado de #cmd("load_image").]),
  [`TransferService::begin()`], [Inicia el verificador de imágenes con la clave pública del operador e indica si es válida],
  [`availableVersion()`, `availableProgram()`], [Devuelven la versión disponible y el programa de su imagen],
  [`TransferService::loadImage()`], [Verifica la imagen que carga el operador, la guarda como imagen disponible si su versión es más nueva e inicia su primera ráfaga],
  [`TransferService::setFragmentSize()`], [Cambia el tamaño de los fragmentos de las ráfagas siguientes],
  [`TransferService::reportTransfer()`], [Emite el evento `transfer` con las versiones, la recepción en curso y el tamaño de fragmento],
  [`TransferService::handleFragment()`], [Ofrece a la recepción en curso un fragmento de una versión más nueva que la disponible, emite `fragment_rx` y, cuando la imagen está completa, la verifica],
  [`TransferService::handleReport()`], [Suma a las ráfagas los fragmentos que pide un reporte dirigido al nodo],
  [`TransferService::onNeighborHello()`], [Encola una ráfaga cuando un vecino anuncia una versión disponible más vieja y pide la activación cuando un vecino ya ejecuta la versión disponible],
  [`TransferService::isBurstInProgress()`], [Indica si el nodo envía o recibe una ráfaga],
  [`TransferService::buildNextFrame()`], [Escribe el reporte o el fragmento siguiente, si corresponde alguno],
  [`onTransmitStarted()`, `onTransmitDone()`, \ `onTransmitFailed()`], [Siguen la transmisión de cada fragmento y emiten `burst_done` cuando termina la ráfaga],
  [`TransferService::completeReception()`], [Verifica la imagen recibida: la guarda como imagen disponible o la descarta con `image_rejected`],
  [`TransferService::installImage()`], [Guarda una imagen verificada como imagen disponible, emite `image`, descarta las ráfagas de la anterior y encola una ráfaga completa],
  [`TransferListener::activeVersion()`, \ `onAvailableVersionChanged()`, \ `onActivationWanted()`], [Dan la versión activa y reciben el aviso de que cambió la versión disponible o de que un vecino ya la ejecuta],

  archivo("activation_controller.h, activation_controller.cpp", [Clase `ActivationController`: la versión activa y la VM que la ejecuta, con la regla de activación para sus tres causas (la consola, un #msg("HELLO") y un vecino que ya ejecuta la versión); emite `activation`, `vm`, `vm_print`, `vm_fault` y `program`. Implementa `TransferListener`.]),
  [`ActivationController::begin()`], [Conecta el controlador con la transferencia y la presencia e inicia la VM con los pines del modelo de placa],
  [`ActivationController::activeVersion()`], [Devuelve la versión activa],
  [`lastFault()`, `hasFaultedSinceReport()`, \ `clearFaultReport()`], [Informan la última falla de la VM y si el programa falló desde el último #msg("HELLO"), y reinician esa marca],
  [`ActivationController::activateAvailable()`], [Aplica la regla de activación: carga y arranca el programa de la imagen disponible solo si su versión es más nueva que la versión activa],
  [`onAvailableVersionChanged()`], [Pide un #msg("HELLO") inmediato cuando cambia la versión disponible],
  [`onActivationWanted()`], [Activa la versión disponible cuando la transferencia avisa que un vecino ya la ejecuta],
  [`ActivationController::loadRegisters()`], [Carga los registros de la VM con los valores del operador y emite `vm`],
  [`reportVirtualMachine()`, `reportProgram()`], [Emiten los eventos `vm` y `program`],
  [`ActivationController::poll()`], [Ejecuta un bloque de instrucciones del programa, respeta las esperas de `PRINT` y `SLEEP`, emite `vm_print` y `vm_fault` y arranca de nuevo el programa después de `HALT` o de una falla],
)

== Imagen: ```txt src/image/```

Define la cabecera de la imagen y verifica una imagen completa antes de que el nodo la acepte.

#funciones(
  archivo("image_format.h", [Estructura `ImageHeader`: banderas, versión y largo del programa; sus largos y desplazamientos están en el contrato. No declara funciones.]),

  archivo("image_verifier.h, image_verifier.cpp", [Clase `ImageVerifier`, que verifica una imagen completa con libsodium; clase `ImageRejection`, que lleva el motivo del rechazo]),
  [`ImageVerifier::begin()`], [Inicia libsodium y decodifica la clave pública del operador],
  [`ImageVerifier::verify()`], [Verifica una imagen en el orden del contrato: formato, firma Ed25519 del operador y validación del programa],
  [`ImageVerifier::checkFormat()`], [Verifica el largo de la imagen y los campos de su cabecera],
  [`ImageVerifier::checkSignatureAndProgram()`], [Verifica la firma y valida el programa de una imagen cuyo formato ya es correcto],
  [`ImageRejection::reject()`], [Guarda el motivo del rechazo y escribe la explicación que lleva el error `invalid_image`],
  [`ImageRejection::reason()`], [Devuelve el motivo del rechazo],
)

== Transferencia: ```txt src/transfer/```

Lleva el estado de una transferencia en sus dos extremos: la recepción en curso de una imagen y las ráfagas de la imagen disponible, con su reparación.

#funciones(
  archivo("image_reception.h, image_reception.cpp", [Clase `ImageReception`: la recepción en curso de una imagen, que anota los bytes recibidos y no los fragmentos, para combinar fragmentos de distinto tamaño. `FragmentReceipt` informa qué pasó con cada fragmento.]),
  [`ImageReception::reset()`], [Descarta la recepción en curso],
  [`isActive()`, `version()`], [Indican si hay una recepción en curso y de qué versión],
  [`ImageReception::offer()`], [Incorpora un fragmento a la recepción; uno de una versión más nueva la reemplaza y uno que no deja ningún largo posible la reinicia],
  [`isLengthKnown()`, `isComplete()`, \ `imageLength()`, `image()`], [Indican si ya se conoce el largo y si llegaron todos los bytes; devuelven además el largo y los bytes de la imagen],
  [`ImageReception::missingByteCount()`], [Devuelve la cantidad de bytes que faltan],
  [`ImageReception::buildReport()`], [Arma el reporte con cada fragmento al que le falta algún byte],
  [`ImageReception::isBurstInProgress()`], [Indica si se espera el fin de una ráfaga],
  [`ImageReception::isReportDue()`], [Indica si corresponde enviar un reporte: terminó la ráfaga o un reporte no tuvo respuesta, y faltan bytes],
  [`ImageReception::onReportSent()`], [Programa la repetición del reporte por si no llega ningún fragmento],
  [`lastSource()`, `fragmentCount()`, \ `reportCount()`, `startMillis()`], [Devuelven el nodo que envió el último fragmento, las cantidades de fragmentos y de reportes y el inicio de la recepción],
  [`ImageReception::narrowBounds()`], [Acota el largo posible de la imagen con los datos de un fragmento],

  archivo("burst_scheduler.h, burst_scheduler.cpp", [Clase `BurstScheduler`: las ráfagas de la imagen disponible, la que está en curso y las que esperan, sin estado por receptor. `BurstSummary` resume cada ráfaga para sus eventos.]),
  [`BurstScheduler::setImage()`], [Recibe una imagen nueva y descarta las ráfagas de la anterior],
  [`BurstScheduler::requestFullBurst()`], [Encola una ráfaga con todos los fragmentos de la imagen],
  [`hasBurst()`, `isFragmentDue()`], [Indican si hay una ráfaga en curso o en espera y si corresponde enviar un fragmento],
  [`BurstScheduler::mergeReport()`], [Suma los fragmentos de un reporte a una ráfaga del mismo tamaño o encola una ráfaga nueva: es la reparación],
  [`BurstScheduler::takeNextFragment()`], [Entrega el fragmento siguiente de la ráfaga en curso, en orden de índice],
  [`BurstScheduler::onFragmentStarted()`], [Anota el inicio de la transmisión de un fragmento],
  [`onFragmentSent()`, `onFragmentFailed()`], [Indican si la ráfaga terminó con ese fragmento y, en ese caso, la resumen],
)

== Máquina virtual: ```txt src/vm/```

Implementa la micro VM de registros que ejecuta el programa activo: valida el programa antes de cargarlo, lo ejecuta en bloques de instrucciones y accede a los pines GPIO a través de una interfaz.

#funciones(
  archivo("virtual_machine.h, virtual_machine.cpp", [Clases `ValidProgram` (un programa validado, el único que la VM carga) y `VirtualMachine` (registros, contador de programa, pila de retorno y memoria de programa). `ProgramDefect` indica dónde y por qué falla una validación y `VmStep` cómo terminó cada bloque.]),
  [`validateProgram()`], [Valida un programa completo sin ejecutarlo: opcodes, registros, instrucciones enteras y destinos de los saltos],
  [`ValidProgram::code()`, `length()`], [Devuelven los bytes y el largo del programa],
  [`ValidProgram::copyTo()`], [Copia el programa a otra zona de memoria y devuelve la copia],
  [`VirtualMachine::begin()`], [Recibe el puerto de pines y el GPIO de cada pin de la VM en la placa],
  [`VirtualMachine::loadProgram()`], [Reemplaza el programa activo por una copia del programa dado, con su versión, y libera los pines],
  [`VirtualMachine::setRegisters()`], [Carga los valores de los registros],
  [`VirtualMachine::startVM()`], [Arranca el programa desde la dirección 0, con la pila de retorno vacía y los pines sin configurar],
  [`VirtualMachine::execute()`], [Ejecuta hasta una cantidad dada de instrucciones y se detiene antes en un `PRINT`, un `SLEEP`, un `HALT` o una falla],
  [`hasProgram()`, `isRunning()`, `version()`, \ `programLength()`, `program()`], [Informan si hay un programa cargado, si está en ejecución, su versión, su largo y sus bytes],
  [`startCount()`, `printCount()`, \ `stackDepth()`, `registerValue()`], [Devuelven la cantidad de arranques y de salidas, la profundidad de la pila de retorno y el valor de un registro],
  [`printedRegister()`, `sleepMillis()`], [Devuelven el registro que nombra el último `PRINT` y la espera que pide el último `SLEEP`],
  [`fault()`, `faultAddress()`, `lastFault()`, \ `hasFaultedSinceReport()`, `clearFaultReport()`], [Informan la falla que detuvo el programa, su dirección y el estado de fallas que lleva la respuesta de estado],
  [`checkInstruction()`], [Verifica que una instrucción tenga un opcode conocido, registros válidos y todos sus bytes dentro del programa],
  [`applyOperation()`], [Calcula el valor que una instrucción aritmética o lógica escribe en su registro],
  [`VirtualMachine::executePinInstruction()`], [Ejecuta `PINM`, `PINR` o `PINW` sobre el GPIO que la placa le asigna al pin de la VM],

  archivo("pin_port.h", [Interfaz `PinPort` de los pines GPIO que manejan `PINM`, `PINR` y `PINW`, y enumeración `PinDirection`]),
  [`PinPort::configure()`, `read()`, \ `write()`, `release()`], [Configuran, leen, escriben y liberan un pin; en la placa las implementa `BoardPinPort` y en las pruebas, un puerto que anota los niveles],
)

== Consola: ```txt src/console/```

Lleva el flujo de eventos y los comandos entre el nodo y el panel de control por dos transportes (el puerto serie y el WiFi) y define la gramática de los argumentos.

#funciones(
  archivo("event_sink.h, event_sink.cpp", [Clase `EventSink`: la salida de los eventos JSON, de los errores y del texto de depuración. La interfaz `EventOutput` es el destino de las líneas, que en la placa implementa `Console`.]),
  [`EventSink::begin()`], [Conecta la salida de los eventos con su destino],
  [`EventSink::beginEvent()`], [Empieza un evento del contrato con los campos comunes `t` y `ev`],
  [`EventSink::writeEvent()`], [Escribe el evento como una línea JSON; su segunda forma agrega al final un campo con bytes en hexadecimal, como el programa del evento `program`],
  [`EventSink::error()`], [Emite un evento `error` seguido de su texto de depuración],
  [`EventSink::debug()`], [Escribe texto de depuración en la consola y en el OLED],
  [`EventSink::writeText()`], [Escribe una línea de texto solo en la consola],
  [`EventSink::droppedLineCount()`], [Devuelve la cantidad de líneas descartadas por falta de lugar],
  [`EventOutput::eventMillis()`, `writeLine()`, \ `showDebugText()`], [Dan la marca de tiempo de un evento, escriben una línea en todos los transportes y muestran texto en el OLED],

  archivo("event_fields.h, event_fields.cpp", [Formato de los campos de los eventos]),
  [`roundToDecimals()`], [Redondea una medición a los decimales que pide el contrato],
  [`setNodeId()`, `setOptionalNodeId()`, \ `addNodeId()`], [Agregan un identificador de nodo como cuatro dígitos hexadecimales; el opcional escribe `null` cuando no hay nodo],
  [`setRssi()`, `setSnr()`, `setLinkQuality()`], [Agregan el RSSI y el SNR con los decimales del contrato],
  [`setErrorFields()`], [Agrega los campos del evento `error`: comando, motivo, detalle y código de RadioLib],

  archivo("console.h, console.cpp", [Clase `Console`: la consola en la placa, que implementa `EventOutput` sobre los dos transportes y el OLED]),
  [`Console::begin()`], [Recibe los transportes y el OLED],
  [`Console::readCommand()`], [Entrega una línea de comando que llegó por cualquiera de los transportes],
  [`Console::eventMillis()`], [Devuelve los milisegundos transcurridos desde el arranque],
  [`Console::writeLine()`], [Escribe una línea en todos los transportes y devuelve en cuántos se descartó],
  [`Console::showDebugText()`], [Agrega una línea al texto de depuración del OLED],

  archivo("serial_transport.h, serial_transport.cpp", [Clase `SerialTransport`: la consola por el puerto serie USB, con escrituras que nunca bloquean]),
  [`SerialTransport::begin()`], [Dimensiona los búferes e inicia el puerto serie],
  [`SerialTransport::readLine()`], [Entrega una línea completa recibida y marca la que supera el largo máximo],
  [`SerialTransport::writeLine()`], [Escribe una línea, o la descarta si no entra en el búfer de transmisión],

  archivo("wireless_transport.h, wireless_transport.cpp", [Clase `WirelessTransport`: la consola por WebSocket sobre el punto de acceso WiFi propio del nodo; `WirelessChange` dice qué cambió en el punto de acceso]),
  [`WirelessTransport::begin()`], [Nombra el punto de acceso con el identificador del nodo y lo enciende],
  [`start()`, `stop()`], [Encienden y apagan el punto de acceso a pedido del operador],
  [`isEnabled()`, `ssid()`, `channel()`, \ `clientCount()`], [Informan el estado del punto de acceso, su nombre, su canal y la cantidad de clientes],
  [`WirelessTransport::takeStateChange()`], [Devuelve el cambio ocurrido desde la llamada anterior],
  [`WirelessTransport::readLine()`], [Entrega una línea de comando enviada por un cliente],
  [`WirelessTransport::writeLine()`], [Envía una línea a todos los clientes conectados, o la descarta si ya esperan demasiadas líneas],
  [`handleConsole()`, `closeSession()`, \ `sendOutboundLine()`], [Atienden el WebSocket en la tarea del servidor HTTP: solo mueven líneas por colas acotadas y llevan la cuenta de los clientes],

  archivo("command_line.h, command_line.cpp", [Clase `CommandLine`: las palabras de una línea de comando; la constante `MAXIMUM_COMMAND_LINE_LENGTH` es la línea más larga que aceptan los transportes]),
  [`CommandLine::CommandLine()`], [Separa la línea en palabras sin copiarla],
  [`wordCount()`, `wordAt()`, `commandWord()`], [Devuelven la cantidad de palabras, una palabra por su posición y el nombre del comando],

  archivo("argument_reader.h, argument_reader.cpp", [Gramática de los valores de los comandos]),
  [`parseUnsignedNumber()`], [Lee un número sin signo, en decimal o en hexadecimal con `0x`],
  [`parseRegisterValue()`], [Lee un valor de registro, que admite un signo menos],
  [`parseNodeIdentifier()`], [Lee un identificador de nodo, de uno a cuatro dígitos hexadecimales],
  [`parseDecimalFraction()`], [Lee una fracción decimal, como la frecuencia `915.9`],
  [`writeRangeDetail()`], [Escribe el detalle de `out_of_range`: el nombre del valor y su rango],
)

== Pantalla: ```txt src/display/```

Muestra texto de depuración en el OLED de la placa sin demorar a la radio.

#funciones(
  archivo("debug_display.h, debug_display.cpp", [Clase `DebugDisplay`: el OLED de 128 por 64 píxeles, con una fila de estado fija y cinco filas de texto de depuración que se desplazan]),
  [`DebugDisplay::begin()`], [Inicia el OLED y la ventana de texto],
  [`DebugDisplay::setStatusLine()`], [Cambia el texto de la fila de estado],
  [`DebugDisplay::appendLine()`], [Agrega una línea al texto de depuración],
  [`DebugDisplay::poll()`], [Redibuja la pantalla solo si algo cambió y con un intervalo mínimo entre redibujos],
)

== Tiempo y codificación: ```txt src/timing/``` y ```txt src/encoding/```

Funciones auxiliares sin estado propio del protocolo: comparación de lecturas del reloj, medición de tramas consecutivas y conversión de bytes.

#funciones(
  archivo("timing/millisecond_clock.h", [Comparación de lecturas de `millis()` que admite la vuelta del contador]),
  [`elapsedMillis()`], [Devuelve los milisegundos entre dos lecturas, negativos si la segunda es anterior],
  [`hasReached()`], [Indica si una lectura alcanzó un plazo],
  [`isEarlier()`], [Indica si una lectura es anterior a otra],

  archivo("timing/transmission_span.h", [Clase `TransmissionSpan`: tramas enviadas una tras otra, para las ráfagas y las corridas]),
  [`recordStart()`, `recordEnd()`], [Anotan el inicio de la primera trama y el fin de cada una],
  [`sentCount()`, `durationMicros()`], [Devuelven la cantidad de tramas enviadas y el tiempo desde el inicio de la primera hasta el fin de la última],

  archivo("encoding/hex_codec.h, encoding/hex_codec.cpp", [Bytes escritos como dígitos hexadecimales: las imágenes de #cmd("load_image"), la clave pública del operador y el evento `program`]),
  [`hexadecimalDigitValue()`], [Devuelve el valor de un dígito hexadecimal, o -1 para cualquier otro carácter],
  [`decodeHexBytes()`], [Convierte un texto de dígitos hexadecimales en bytes y rechaza el que tiene otros caracteres, una cantidad impar o más bytes que la capacidad],
  [`encodeHexBytes()`], [Escribe cada byte como dos dígitos hexadecimales en minúscula],

  archivo("encoding/byte_order.h", [Enteros de varios bytes en orden little-endian, como viajan en la trama]),
  [`writeUint16()`, `writeUint32()`], [Escriben un entero de 16 o de 32 bits],
  [`readUint16()`, `readUint32()`], [Leen un entero de 16 o de 32 bits],
)

== Pruebas en la computadora: ```txt tests/```

Pruebas de los módulos que no dependen del hardware, que se compilan y se ejecutan en la computadora. Cada archivo ```txt *_tests.cpp``` prueba un módulo o una carpeta de ```txt src/```.

#funciones(
  archivo("run_host_tests.sh", [Compila y ejecuta las pruebas con todo `src/` salvo los archivos que necesitan la placa; después compara los eventos que escriben con `firmware-console-lines.jsonl`]),
  archivo("host_test_harness.h, host_test_harness.cpp", [Arnés de las pruebas: la macro `J5_HOST_TEST` registra cada prueba, `CHECK` anota cada comprobación y `main()` las ejecuta en orden]),
  archivo("console_line_recorder.h, console_line_recorder.cpp", [Consola de un nodo bajo prueba (`RecordingEventOutput` y `RecordingConsole`): guarda las líneas que escribe, el texto del OLED y la lectura del reloj]),
  archivo("recording_pin_port.h", [Puerto de pines `RecordingPinPort`, que reemplaza al circuito: la prueba fija el nivel de cada entrada y lee cómo quedó cada pin]),
  archivo("signed_image_builder.h, signed_image_builder.cpp", [Función `buildSignedImage()`: arma una imagen firmada con la clave de desarrollo del operador]),
  archivo("simulated_network.h, simulated_network.cpp", [Nodos bajo prueba (`SimulatedNode`) conectados por un medio simulado (`SimulatedMedium`) que reemplaza a las radios y puede perder tramas o limitar qué nodos se escuchan]),
  archivo("generated_test_vectors.h", [Vectores de prueba generados desde `firmware/protocol/test-vectors/`; no se edita a mano]),
  archivo("stubs/esp_random.h", [Reemplazo del generador de números aleatorios de ESP-IDF]),
  archivo("frame_tests.cpp", [Trama: disposición de la cabecera, etiqueta del vector compartido, versión del protocolo dentro de la etiqueta y reglas de largo]),
  archivo("message_tests.cpp", [Cuerpos de todos los mensajes: ida y vuelta por su códec y rechazo de los mal formados]),
  archivo("duplicate_filter_tests.cpp", [Descarte de tramas repetidas por origen, época y secuencia]),
  archivo("neighbor_table_tests.cpp", [Tabla de vecinos: alta, actualización, vencimiento y reemplazo]),
  archivo("transmit_queue_tests.cpp", [Cola de transmisión: orden de las tramas, resultado que escucha cada dueño, tiempos de la trama en el aire y #cmd("resend")]),
  archivo("time_on_air_tests.cpp", [Fórmula del tiempo de aire contra los casos de referencia que también revisa el panel de control]),
  archivo("response_deadline_tests.cpp", [Plazos de `echo_lost` y `run_end` contra los vectores del contrato]),
  archivo("radio_command_tests.cpp", [Parámetros de radio y pares clave y valor del comando #cmd("radio"), con los textos de sus errores]),
  archivo("console_command_tests.cpp", [Comandos de la consola: palabras de la línea, gramática de los argumentos, precondiciones, errores y efecto sobre los servicios]),
  archivo("event_fields_tests.cpp", [Formato de los campos de los eventos]),
  archivo("hex_codec_tests.cpp", [Codificación hexadecimal]),
  archivo("service_tests.cpp", [Salida de los eventos, servicios de presencia, eco, pedido de estado y corridas, controlador de activación y eventos del nodo, con las líneas exactas que escriben]),
  archivo("transfer_service_tests.cpp", [Servicio de transferencia: #cmd("load_image"), ráfagas, recepción y activaciones que pide]),
  archivo("node_services_tests.cpp", [Política de `NodeServices` sobre el medio simulado: controles de la recepción, armado de las tramas, qué sale cuando el transmisor está libre, una actualización entre dos nodos con su reparación y los pedidos de estado a través de varios nodos]),
  archivo("image_verifier_tests.cpp", [Verificación de imágenes con la imagen firmada de los vectores compartidos y con imágenes defectuosas]),
  archivo("image_reception_tests.cpp", [Recepción de una imagen: bytes recibidos, cotas del largo, reporte y plazos]),
  archivo("burst_scheduler_tests.cpp", [Ráfagas: orden de los fragmentos, suma de los reportes y resumen de cada ráfaga]),
  archivo("virtual_machine_tests.cpp", [VM: programas de los vectores compartidos, validación de programas, pines GPIO y estado de fallas]),
)

== Contrato del protocolo: ```txt protocol/```

Fuente única de los valores que comparten el firmware y el panel de control, con los vectores de prueba que revisan los dos lados. No contiene código: de estos archivos se generan los encabezados del firmware.

#funciones(
  archivo("contract.json", [Valores base del protocolo: versiones, identificadores de nodo, trama, modelos de placa, cuerpos de los mensajes, imagen, VM con la forma y el efecto de cada instrucción, parámetros de radio, tabla de comandos de la consola, plazos, nombres de los eventos y vocabularios de sus campos]),
  archivo("default_operator_key.pem", [Clave privada Ed25519 de desarrollo del operador, con la que se firman las imágenes de prueba; su clave pública es el valor por defecto de `J5_OPERATOR_PUBLIC_KEY`]),
  archivo("README.md", [Descripción de cada archivo del contrato, de los archivos generados y de las convenciones]),
  archivo("test-vectors/frame.json", [Tramas autenticadas con la clave de red por defecto, con sus campos, su cuerpo y la trama completa]),
  archivo("test-vectors/signed-image.json", [Imagen firmada con la clave de desarrollo, con su cabecera, su mensaje firmado y su firma]),
  archivo("test-vectors/time-on-air.json", [Casos de referencia de la fórmula de Semtech del tiempo de aire]),
  archivo("test-vectors/response-deadlines.json", [Plazos de `echo_lost` y `run_end` para tiempos de aire e intervalos dados]),
  archivo("test-vectors/virtual-machine.json", [Programas de la VM con los valores que imprimen, sus registros y su falla; también programas que la validación rechaza]),
  archivo("test-vectors/firmware-console-lines.jsonl", [Cada evento distinto que escriben las pruebas del firmware; lo escribe `run_host_tests.sh` y lo lee el panel de control con su parser]),
  archivo("test-vectors/console-command-lines.jsonl", [Cada línea de comando que arma el panel de control en los límites de sus argumentos; las pruebas del firmware pasan cada una por la tabla de comandos]),
)
