#import "../utils/report_helpers.typ": *

= Descripción general del proyecto <sec-descripcion>

== Introducción

Las redes de dispositivos embebidos distribuidos a lo largo de un territorio, como sensores agrícolas, estaciones meteorológicas o nodos de telemetría, comparten un problema práctico: una vez instalados, actualizar el software que ejecutan exige que un operador se movilice hasta cada uno de los nodos. La actualización remota OTA resulta una solución atractiva a ese problema. Típicamente, las actualizaciones OTA se realizan sobre WiFi o red celular, como es el caso de los teléfonos celulares, pero eso limita el alcance y aumenta la complejidad de los dispositivos. LoRa, en cambio, ofrece kilómetros de alcance a cambio de tasas de datos de unos pocos kilobits por segundo y paquetes de a lo sumo 255 bytes.

El problema tiene antecedentes en las redes de sensores inalámbricos, donde protocolos como Deluge @hui2004deluge y Trickle @levis2004trickle resolvieron la propagación de código sobre radiofrecuencia de baja potencia mediante diseminación epidémica y reenvío selectivo. Este proyecto toma esas ideas y las lleva a un escenario acotado: una red de microcontroladores ESP32 con antenas LoRa donde se distribuye un _símil firmware_, es decir, programas para una VM ligera que cada nodo ejecuta.

El sistema que se entrega es una red de placas Heltec WiFi LoRa 32 en la que todos los nodos ejecutan el mismo firmware y ninguno tiene un rol fijo. El operador escribe un programa en el panel de control, una aplicación web que se conecta a cualquier nodo por USB o por WiFi, lo firma como imagen y lo carga en ese nodo. La red distribuye la imagen por LoRa de vecino en vecino, repara los fragmentos que se pierden y, cuando el operador da la orden, todos los nodos pasan a ejecutar el programa nuevo en su micro VM. Desde el mismo panel se observa el estado de toda la red, incluidos los nodos que quedan fuera del alcance de radio del nodo conectado, y se miden los enlaces y cada actualización.

Esta sección separa lo que propuso el plan de proyecto (@sec-propuesta), lo que cambió a partir de las evaluaciones de la cátedra (@sec-cambios-catedra) y lo que resultó de decisiones de desarrollo (@sec-decisiones). El funcionamiento del sistema se presenta en la @sec-esquema y su software, en la @sec-software.

== Propuesta original <sec-propuesta>

El plan de proyecto, entregado en septiembre, partía de la versión más básica del problema, con dos MCU con módulos LoRa y una micro VM para procesamiento numérico en cada uno. Cualquiera de los dos nodos se conecta a una computadora, recibe la versión nueva del programa, la transmite a su par y ambos se coordinan para ejecutarla. Como objetivo secundario, condicionado a la disponibilidad de más placas, el plan extendía el sistema a tres o más nodos, de modo que el enlace punto a punto fuera el caso particular de una red en malla.

=== Objetivos

El objetivo general del proyecto es diseñar, implementar y evaluar un sistema de actualización OTA de programas ejecutables sobre una red descentralizada de nodos ESP32 con LoRa, en el que cada nodo corre los programas sobre una micro VM propia.

En particular, los *objetivos principales* se desglosan en:
#set enum(numbering: "a)")
+ especificar e implementar una micro VM de bytecode para procesamiento numérico entero, con su formato de programa, su herramienta de ensamblado y un intérprete de referencia que permita verificar la correctitud de la ejecución en los nodos;
+ especificar e implementar un protocolo de distribución OTA sobre LoRa entre dos nodos, con fragmentación, detección y reparación de pérdidas y activación coordinada de la versión nueva con confirmación al origen;
+ permitir que cualquier nodo actúe como origen de una actualización al conectarlo por USB o por WiFi#footnote[El plan solo preveía la conexión por USB; la conexión por WiFi se agregó a pedido de la cátedra (@sec-cambios-catedra).] <footnote-serial-wifi> a la computadora, sin roles fijos;
+ implementar las herramientas necesarias para analizar métricas de desempeño y correctitud y analizar los resultados;
+ desarrollar un panel de control que se conecte por USB o por WiFi@footnote-serial-wifi a cualquier nodo para cargar programas, observar el estado de la red y visualizar las métricas;
+ asegurar el origen de los programas mediante firma digital de la imagen y autenticación de cada paquete, para evitar manipulaciones externas.

Además, se definen como *objetivos secundarios*:
#set enum(numbering: "a)")
+ extender el protocolo a tres o más nodos en malla, con retransmisión multisalto, control de colisiones entre retransmisores y descubrimiento automático de los nodos de la red mediante mensajes periódicos de presencia;
+ extender las métricas definidas a una red en malla y analizar los resultados;
+ armar un nodo portable alimentado a batería que permita conectarse a la red desde cualquier punto.
#set enum(numbering: "1.")

=== Requerimientos

*Requerimientos funcionales*
#enum(numbering: "RF1)")[
  *Ejecución continua*. Cada nodo debe ejecutar de forma permanente el programa que tiene activo, y sus resultados deben poder observarse desde una computadora conectada a cualquier nodo de la red.
][
  *Carga*. Un operador debe poder cargar una nueva versión de programa desde una computadora conectada por USB o por WiFi@footnote-serial-wifi a cualquier nodo, sin que ese nodo requiera un rol, un firmware o una configuración distintos de los demás.
][
  *Distribución*. Toda versión cargada en un nodo debe llegar completa e idéntica a todos los demás nodos de la red, aun cuando el enlace de radio pierda paquetes.
][
  *Activación coordinada*. Ningún nodo debe ejecutar la versión nueva antes de que el nodo origen lo ordene y el origen solo debe ordenarlo cuando todos los nodos conocidos dispongan de la versión completa. Hasta ese momento, cada nodo debe seguir ejecutando su versión anterior sin interrupciones.
][
  *Confirmación*. El nodo origen debe informar al operador cuándo todos los nodos de la red quedaron ejecutando la versión nueva y, vencido un plazo, cuáles no lo hicieron. El operador debe poder forzar la activación en los nodos que ya disponen de la versión o abortar la actualización.
][
  *Convergencia*. Si se inician dos actualizaciones de forma concurrente desde nodos distintos, la red debe converger a una única versión, la más nueva, y nunca deben coexistir dos programas distintos bajo el mismo número de versión. Un conflicto de ese tipo debe ser visible para el operador.
][
  *Aislamiento de fallas*. Un programa defectuoso (lazo infinito, división por cero, acceso inválido) no debe impedir que el nodo siga participando de la red ni recibiendo actualizaciones. El error debe quedar registrado y ser visible para el operador.
][
  *Verificabilidad*. Debe poder comprobarse desde la computadora que el resultado que produce cada nodo es el esperado para el programa y la versión que tiene activos.
][
  *Reinicio*. Un nodo que se reinicia debe quedar en un estado conocido, informarlo al resto de la red y volver a la versión vigente de forma automática, sin intervención del operador.
][
  *Observabilidad*. Desde una computadora conectada a cualquier nodo, el operador debe poder conocer la versión que ejecuta cada nodo, sus últimos resultados, sus errores, el progreso de la actualización en curso y la calidad de los enlaces de radio.
][
  *Registro de métricas*. El sistema debe registrar por sí mismo los datos necesarios para calcular las métricas de la @tabla-metricas y permitir exportarlos.
][
  *Autenticidad*. Un nodo solo debe instalar versiones cuya procedencia de un operador autorizado y cuya integridad pueda verificar. Debe descartar sin efecto alguno cualquier imagen o mensaje que no supere esa verificación. La capacidad de autorizar una versión debe residir en el operador y no en los nodos: un nodo comprometido no debe poder hacer que los demás acepten un programa.
][
  *Alcance multisalto* _(secundario)_. Una actualización debe llegar a nodos que están fuera del alcance de radio directo del origen, siempre que exista una cadena de nodos intermedios que los conecte.
][
  *Descubrimiento* _(secundario)_. La red debe determinar por sí misma qué nodos la integran, sin una lista configurada de antemano, y reflejar la aparición o la desaparición de un nodo dentro de un plazo acotado.
]
#pagebreak(weak: true)
*Requerimientos no funcionales*
#enum(numbering: "RNF1)")[
  *Tiempo*. No hay requerimientos de tiempo real estricto. Sí se exige que la ejecución de un programa nunca demore la atención de la radio más allá de una cota fija, de modo que ningún paquete se pierda por culpa del programa, y que una actualización completa entre dos nodos se complete en un tiempo compatible con una demostración en vivo.
][
  *Autonomía*. El sistema debe funcionar sin conexión a Internet. Una actualización ya iniciada debe completarse aunque la computadora se desconecte del nodo origen.
][
  *Uniformidad*. Todos los nodos deben correr el mismo código fuente, compilado una vez por cada modelo de placa#footnote[El plan preveía un único modelo de placa; después se sumaron placas de un segundo modelo (@sec-decisiones).], sin variantes por rol, y el diseño debe admitir al menos cuatro nodos sin cambios en él.
][
  *Entregables*. El firmware se entrega como proyecto de Arduino, según lo requiere la cátedra. El panel de control debe poder ejecutarse sin conexión a Internet en una computadora con navegador basado en Chromium y conectarse a un nodo por USB o por WiFi@footnote-serial-wifi.
][
  *Regulación*. El sistema debe operar en la banda de uso libre de 915 a 928 MHz vigente en Argentina según la Res. ENACOM 4653/2019 @enacom_915, lo que con estas placas implica canales de 500 kHz#footnote[El plan no precisaba la resolución ni el ancho del canal; se agregaron en el informe de avance de octubre (@sec-decisiones).].
]

=== Métricas

El plan definió además las métricas de la @tabla-metricas, que la red mide por sí misma a partir del flujo de eventos que emiten los nodos. El método con que se mide cada una en el sistema entregado y los resultados están en el @apendice-mediciones.

#figure(caption: [Métricas definidas para el sistema.], {
  set text(size: 9.5pt)
  table(
    columns: (auto, 1fr, auto, 1fr),
    align: (left, left, center, left),
    stroke: none,
    table.hline(),
    table.header([*Métrica*], [*Definición*], [*Unidad*], [*Método*]),
    table.hline(),
    [M1.\ Tiempo de convergencia],
    [Desde que la computadora entrega la imagen al origen hasta que el último nodo confirma la activación],
    [s],
    [Marcas de tiempo del origen; en función del tamaño de imagen y de la cantidad de nodos],
    [M2.\ Eficiencia de la inundación],
    [Transmisiones totales en la red dividido el mínimo teórico (fragmentos por cantidad de nodos menos uno)],
    [—],
    [Contadores de transmisión de cada nodo reportados en los mensajes de presencia],
    [M3.\ Pérdida y reparación],
    [Porcentaje de fragmentos faltantes en el primer reporte de cada nodo y cantidad de rondas de reparación],
    [%],
    [Bitmaps de los reportes recibidos por el origen],
    [M4.\ Latencia de ida y vuelta (RTT)],
    [Tiempo entre un mensaje dirigido a un nodo y su respuesta],
    [ms],
    [Marcas de tiempo del origen; por cantidad de saltos],
    [M5.\ Correctitud de la VM],
    [Ticks cuya salida coincide con el intérprete de referencia sobre el total],
    [%],
    [Comparación en el panel entre lo reportado por los nodos y la ejecución de referencia],
    [M6. (_secundaria_)\ Calidad de enlace],
    [RSSI y SNR de los mensajes de presencia de cada vecino],
    [dB],
    [Lectura del transceptor en cada recepción],
    [M7. (_secundaria_)\ Recursos],
    [Uso de RAM y flash del firmware],
    [bytes],
    [Reporte del compilador y del sistema en ejecución],
    table.hline(),
  )
}) <tabla-metricas>

== Cambios a partir de las evaluaciones de la cátedra <sec-cambios-catedra>

La evaluación del plan dejó un cambio de funcionalidad. A pedido del docente a cargo, el panel de control se conecta a un nodo también por WiFi, una interfaz que el plan había descartado porque no aporta a la distribución por LoRa. Cada nodo levanta su propio punto de acceso y el WiFi transporta solo los comandos y los eventos entre ese nodo y el panel, mientras que entre nodos la única comunicación sigue siendo LoRa (@sec-replicacion). Con esta conexión, en las pruebas de campo el operador se mueve con el nodo sin depender de un cable.

== Decisiones de desarrollo <sec-decisiones>

El resto de las diferencias con el plan salió de decisiones del grupo durante el desarrollo. Cada una está registrada, con las opciones que se descartaron, como una ADR en la carpeta ```txt docs/adrs/``` del repositorio (@sec-enlaces). La @tabla-decisiones resume las que cambian lo que el sistema hace, y la @sec-cumplimiento indica cómo queda cada requerimiento después de ellas.

#figure(caption: [Decisiones de desarrollo que modifican lo previsto en el plan.], {
  tabla(
    columns: (auto, 1fr, 1.7fr, auto),
    align: (left, left, left, center),
    hl,
    table.header([*Tema*], [*Plan*], [*Sistema entregado*], [*ADR*]),
    hl,
    [Placas],
    [Dos Heltec WiFi LoRa 32 V2],
    [Placas V2 y V4.3 en la misma red, con un único código fuente que se compila una vez por modelo. Las V4.3 se sumaron para tener nodos suficientes para la malla],
    [0001],
    [Micro VM],
    [Máquina de pila que se ejecuta en un tick periódico, con un tope de instrucciones],
    [Máquina de cuatro registros que ejecuta el programa sin fin, en bloques de 64 instrucciones intercalados con la atención de la radio. Se agregaron instrucciones para manejar tres pines GPIO],
    [0008\ 0014],
    [Transferencia],
    [Reparación con un límite fijo de rondas],
    [Cada fragmento alcanza para ubicarlo en la imagen, sin anuncio previo. El receptor pide lo que le falta mientras escuche al nodo que envía, y los #msg("HELLO") llevan la imagen a los vecinos que no la tienen],
    [0009\ 0010],
    [Activación],
    [La decide el nodo origen; una versión que falla al arrancar se revierte sola],
    [La ordena el operador desde el panel y se propaga con los #msg("HELLO"). Ningún nodo vuelve solo a una versión anterior: para revertir, el operador carga el programa anterior con una versión nueva],
    [0011],
    [Malla],
    [Retransmisión de todos los paquetes, con un contador de saltos en la trama],
    [Las imágenes avanzan de vecino en vecino. Solo se retransmiten los pedidos de estado y sus respuestas, que llevan la ruta dentro del mensaje],
    [0005\ 0016],
    [Conflictos de versión],
    [Detección de dos imágenes distintas con la misma versión],
    [No se implementó. La versión que propone el panel es la hora de la computadora, así que el conflicto exige dos cargas en el mismo segundo],
    [0010],
    [Resultados de la VM],
    [Visibles desde una computadora conectada a cualquier nodo],
    [Las salidas del programa se ven solo en el nodo que lo ejecuta. Desde otro nodo se conocen sus versiones y las fallas de su VM],
    [0010\ 0016],
    hl,
  )
}) <tabla-decisiones>
