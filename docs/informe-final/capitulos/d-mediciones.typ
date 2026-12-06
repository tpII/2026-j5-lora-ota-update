#import "../utils/report_helpers.typ": *
#import "../utils/measurement_data.typ": campo, capacidad, coma, porcentaje, porcentaje1

= Mediciones <apendice-mediciones>

Todas las métricas de la @tabla-metricas salen del flujo de eventos que los nodos emiten por la consola y que el panel registra y exporta. Las mediciones de radio de este apéndice se hicieron en octubre, con el enlace entre dos nodos, y las de la actualización y de la malla, en noviembre, con cuatro nodos en línea (@sec-mediciones-actualizacion).

== Método de medición <sec-mediciones>

- *M1, tiempo de convergencia*: lo calcula el panel, desde que envía #cmd("load_image") hasta que todos los nodos del grafo de conexiones anuncian la versión como activa. Como la orden de activar la da el operador, se informa además separado en distribución, hasta que todos la anuncian como disponible, y activación, desde la orden.
- *M2, eficiencia de la inundación*: paquetes transmitidos por todos los nodos durante la actualización, según la diferencia de sus contadores `tx` antes y después, dividido el mínimo teórico. El contador de un nodo lejano llega en su respuesta de estado.
- *M3, pérdida y reparación*: porcentaje de fragmentos marcados en el primer reporte de cada receptor y cantidad de rondas de reparación hasta completar la imagen.
- *M4, latencia de ida y vuelta*: campo `rtt` de cada evento `echo`, para un enlace, y de cada respuesta a un pedido de estado dirigido a un nodo, para una ruta de varios saltos. Cada `echo_lost` o `status_lost` cuenta como pérdida.
- *M5, correctitud de la VM*: cada salida del programa lleva su número desde la activación, y la salida n del nodo se compara con la salida n del intérprete de referencia del panel.
- *M6, calidad de enlace*: `rssi` y `snr` de los eventos `hello`, `test_rx` y `echo`, y la lista de vecinos de cada respuesta de estado, que indica cómo escucha el otro extremo.
- *M7, recursos*: reporte del compilador y campo `heap` del evento `status`.
- *Tiempo de aire*: `toa` medido por interrupción y `toa_calc` por la fórmula de Semtech @semtech_an1200_13, en cada evento `tx`.
- *Capacidad del canal*: corridas de 300 paquetes seguidos por modulación, con el _goodput_ calculado como `received × size × 8 / duration`.

== Prueba básica de capacidad de enlace <sec-mesa>

Con dos V4.3 una al lado de la otra y los parámetros de radio por defecto se obtuvieron los valores de la @tabla-mediciones.

#figure(caption: [Mediciones sobre la mesa con dos V4.3.], {
  tabla(
    columns: (1fr, auto, auto),
    align: (left, right, right),
    hl,
    table.header([*Medida*], [*Medido*], [*Calculado*]),
    hl,
    [Tiempo de aire de un #msg("HELLO") de 26 bytes, SF7, 500 kHz, CR 4/5],
    [15,669 ms],
    [15,424 ms],
    [RTT de un eco de 16 bytes de cuerpo (trama de 32 bytes)],
    [≈ 40 ms],
    [2 × 18,0 ms de aire más procesamiento],
    [RSSI entre las placas a +4 dBm],
    [≈ −35 dBm],
    [—],
    hl,
  )
}) <tabla-mediciones>

La diferencia de unos 245 µs en el tiempo de aire (1,6 %) corresponde a la latencia entre la orden de transmitir por SPI y el comienzo real de la emisión, más la de la interrupción de fin. El RTT no depende de la distancia, sino del SF, del largo del cuerpo y del procesamiento: para 300 m la luz tarda 1 µs.

#pagebreak()
== Prueba de comunicación <sec-campo>

La prueba de comunicación en campo se hizo el 11 de octubre de 2026 sobre la avenida 72 de La Plata. El lugar se eligió como entorno intermedio entre los interiores de la Facultad y el camino semirrural a Punta Lara, donde midió el grupo de 2025 @tdp2_2025: por el cantero central de la avenida corre la vía del Tren Universitario, que da una línea de vista casi constante entre los dos nodos, pero la atraviesan de forma permanente autos y otros obstáculos.

Un nodo quedó fijo en la esquina de 72 y 1 y otro, móvil, se detuvo en las esquinas de 72 con 4, 7, 10, 13, 16 y 19. La @fig-recorrido muestra el recorrido y la @tabla-distancias las distancias relativas, calculadas a partir de las coordenadas GPS tomadas en cada esquina.

#grid(
  columns: (1fr, auto),
  column-gutter: 1.2em,
  align: top,
  [#figure(
    caption: [Recorrido de la campaña sobre la avenida 72, desde la esquina de 1 hasta la de 19. Imagen satelital de Google Maps.],
    image("../fotos/mediciones-mapa.png", width: 100%),
  ) <fig-recorrido>],
  [#figure(
    caption: [Puntos de medición y sus\ distancias relativas a 1 y 72.],
    kind: table,
    {
      set text(size: 9pt)
      table(
        columns: (auto, auto),
        align: (left, right),
        stroke: none,
        inset: (x: 6pt, y: 4pt),
        table.hline(),
        table.header([*Esquina de la Av. 72*], [*Distancia*]),
        table.hline(),
        link("https://maps.google.com/?q=-34.925361,-57.921306")[Avenida 1], [0 m],
        link("https://maps.google.com/?q=-34.928389,-57.924611")[Calle 4], [452 m],
        link("https://maps.google.com/?q=-34.931083,-57.927583")[Avenida 7], [856 m],
        link("https://maps.google.com/?q=-34.934,-57.93075")[Calle 10], [1290 m],
        link("https://maps.google.com/?q=-34.936722,-57.933722")[Avenida 13], [1696 m],
        link("https://maps.google.com/?q=-34.939694,-57.937")[Calle 16], [2142 m],
        link("https://maps.google.com/?q=-34.942361,-57.939917")[Avenida 19], [2540 m],
        table.hline(),
      )
    },
  ) <tabla-distancias>],
)

En cada punto el móvil pidió series de ecos de 4 bytes (tramas de 20 bytes), de 100, 50, 25 o 10 ecos según el tiempo disponible, a 915,9 MHz y 500 kHz, con las combinaciones de SF, tasa de código y potencia de la @tabla-campo. Cada serie da la PDR de ida y vuelta (respuestas recibidas sobre pedidos), la PDR de ida (pedidos servidos en el nodo fijo), el RSSI y el SNR en los dos sentidos y el RTT. La @fig-campo-pdr y la @fig-campo-rssi resumen los resultados según la distancia.

#let serie(modelo, sf, cr, potencias) = {
  let filas = campo.filter(r => (
    r.responder == "D6D8"
      and r.requester_model == modelo
      and r.sf == sf
      and r.cr == cr
      and potencias.contains(r.power_dbm)
      and r.pdr_round_trip != ""
  ))
  filas.sorted(key: r => float(r.distance_m))
}
#let xs(filas) = filas.map(r => float(r.distance_m) / 1000)
#let pdr(filas) = filas.map(r => float(r.pdr_round_trip) * 100)
// Las series detenidas sin respuestas no tienen RSSI.
#let con-rssi(filas) = filas.filter(r => r.forward_rssi_avg != "")
#let rssi(filas) = con-rssi(filas).map(r => float(r.forward_rssi_avg))
#let xs-rssi(filas) = xs(con-rssi(filas))

#figure(
  caption: [PDR de ida y vuelta según la distancia.\ La serie de la V4.3 a SF12 usa 20 dBm a 1696 m y 28 dBm a 2142 y 2540 m.],
  lq.diagram(
    width: 13.5cm,
    height: 6.5cm,
    xlabel: [Distancia al nodo fijo (km)],
    ylabel: [PDR de ida y vuelta (%)],
    xlim: (0.3, 2.65),
    ylim: (-3, 103),
    legend: (position: right + top),
    lq.plot(
      xs(serie("V2", "7", "5", ("10",))),
      pdr(serie("V2", "7", "5", ("10",))),
      label: [V2, SF7, 10 dBm],
      color: blue,
    ),
    lq.plot(
      xs(serie("V2", "7", "5", ("20",))),
      pdr(serie("V2", "7", "5", ("20",))),
      label: [V2, SF7, 20 dBm],
      color: orange,
    ),
    lq.plot(
      xs(serie("V2", "10", "5", ("20",))),
      pdr(serie("V2", "10", "5", ("20",))),
      label: [V2, SF10, 20 dBm],
      color: red,
    ),
    lq.plot(
      xs(serie("V2", "12", "8", ("20",))),
      pdr(serie("V2", "12", "8", ("20",))),
      label: [V2, SF12 4/8, 20 dBm],
      color: gray,
    ),
    lq.plot(
      xs(serie("V4.3", "12", "8", ("20", "28"))),
      pdr(serie("V4.3", "12", "8", ("20", "28"))),
      label: [V4.3, SF12 4/8, 20 a 28 dBm],
      color: purple,
    ),
  ),
) <fig-campo-pdr>

#figure(caption: [RSSI medio de ida (del móvil al nodo fijo) según la distancia.], lq.diagram(
  width: 13.5cm,
  height: 6cm,
  xlabel: [Distancia al nodo fijo (km)],
  ylabel: [RSSI de ida (dBm)],
  xlim: (0.3, 2.65),
  legend: (position: right + top),
  lq.plot(
    xs-rssi(serie("V2", "7", "5", ("10",))),
    rssi(serie("V2", "7", "5", ("10",))),
    label: [V2, SF7, 10 dBm],
    color: blue,
  ),
  lq.plot(
    xs-rssi(serie("V2", "7", "5", ("20",))),
    rssi(serie("V2", "7", "5", ("20",))),
    label: [V2, SF7, 20 dBm],
    color: orange,
  ),
  lq.plot(
    xs-rssi(serie("V2", "10", "5", ("20",))),
    rssi(serie("V2", "10", "5", ("20",))),
    label: [V2, SF10, 20 dBm],
    color: red,
  ),
  lq.plot(
    xs-rssi(serie("V4.3", "12", "8", ("20", "28"))),
    rssi(serie("V4.3", "12", "8", ("20", "28"))),
    label: [V4.3, SF12 4/8, 20 a 28 dBm],
    color: purple,
  ),
)) <fig-campo-rssi>

Con estas mediciones se concluye que:

- *Los enlaces entre modelos funcionan en campo.* Una V2 y una V4.3 intercambiaron ecos en los dos sentidos hasta 1696 m, dos V2 a 452 m con 84 % y dos V4.3 hasta 2142 m con 64 %.
- *Alcance a 500 kHz.* Con la V2 a SF7, el enlace es usable hasta 1290 m (78 % a 20 dBm) y desaparece a 1696 m aun a 20 dBm. SF10 a 20 dBm da 94 % a 1290 m y 10 % a 1696 m. SF12 con CR 4/8 a 20 dBm llega a 1696 m con 24 % desde la V2 y 76 % desde la V4.3. La V4.3 a 28 dBm mantiene 64 % a 2142 m; a 2540 m el nodo fijo recibió 9 de 10 pedidos pero el móvil no recibió ninguna respuesta.
- *Comparación con el informe de 2025.* Aquel grupo, a 125 kHz, obtuvo 50 % a 1250 m con 10 dBm y SF7, y 40 % a 2750 m con 20 dBm y SF12. En esta campaña, a 500 kHz y en una avenida urbana, se obtuvo 8 % a 1290 m con 10 dBm y SF7 y 78 % con 20 dBm. Con la V4.3 a 28 dBm y SF12, el alcance vuelve al orden de los 2,1 a 2,5 km de aquel informe. La diferencia se atribuye sobre todo al mayor ancho de banda, que la regulación no permite reducir (@sec-decisiones).
- *Tasa de código.* A 856 m con SF7 y 20 dBm, pasar de CR 4/5 a 4/8 subió la PDR de 52 % a 92 %. A 1696 m con SF10 no cambió nada: 10 % con las dos.
- *Latencia (M4).* El RTT medio fue de 31,4 ms a SF7, 191,3 ms a SF10 y 873,5 ms a SF12 con CR 4/8, contra dos tiempos de aire de 28,3, 185,3 y 856,1 ms: el procesamiento de un eco cuesta entre 3 y 17 ms, más a mayor SF.
- *Asimetría en el extremo móvil.* A 2142 y 2540 m, el SNR de vuelta fue entre 4 y 6 dB peor que el de ida con RSSI parecidos. A igual señal, peor SNR significa más ruido en el receptor móvil, que estaba junto a una computadora y al tránsito de la avenida. Explica que a 2540 m el fijo oyera 9 de 10 pedidos y el móvil ninguna respuesta.

El barrido de potencia con tramas largas en un punto fijo, que el plan preveía como prueba aparte, no se repitió. La caracterización del alcance según la potencia y el SF con estas mismas placas ya la hicieron los estudiantes del año pasado sobre el camino a Punta Lara @tdp2_2025, y el mal tiempo de los días previos a la entrega de octubre dejó una sola salida posible, que se destinó a la avenida 72. La escalera de potencia con ecos a tres distancias de la @tabla-campo cubre lo que ese barrido habría medido, salvo el efecto del largo de la trama, que queda cubierto por la prueba de capacidad.

#pagebreak()
== Prueba de capacidad completa <sec-capacidad>

La prueba de capacidad se hizo con `EF35` (V2) y `D6D8` (V4.3) conectadas por USB a la misma computadora y a un metro una de otra: el receptor veía entre −27 y −35 dBm. Parámetros: 915,9 MHz, 500 kHz, CR 4/5, cuerpos de 239 bytes (tramas de 255), 300 paquetes seguidos por punto y SF7 a SF12, con la V2 a +2 dBm y la V4.3 a +4 dBm con el LNA puenteado. El panel recorrió los seis puntos en 21 min por dirección, primero con la V2 como emisor y después con la V4.3. Las medidas se detallan en la @tabla-capacidad, y la @fig-capacidad compara el goodput de cada punto con la cota de Semtech.

#let sentido(nombre) = capacidad.filter(r => r.direction == nombre).sorted(key: r => int(r.sf))

#figure(caption: [Goodput medido como fracción de la cota de Semtech, según el SF y el sentido.], lq.diagram(
  width: 12cm,
  height: 5.5cm,
  xlabel: [Factor de dispersión],
  ylabel: [Goodput sobre la cota (%)],
  xlim: (6, 13),
  ylim: (85, 101),
  legend: (position: right + bottom),
  lq.plot(
    sentido("V2 a V4.3").map(r => int(r.sf)),
    sentido("V2 a V4.3").map(r => float(r.goodput_ratio) * 100),
    label: [V2 emite, V4.3 recibe],
    color: blue,
  ),
  lq.plot(
    sentido("V4.3 a V2").map(r => int(r.sf)),
    sentido("V4.3 a V2").map(r => float(r.goodput_ratio) * 100),
    label: [V4.3 emite, V2 recibe],
    color: red,
  ),
)) <fig-capacidad>

Se concluye:

- *Capacidad del canal.* Con SF7 y 500 kHz el goodput sostenido fue de 18,1 kbit/s con la V2 como emisor y 18,4 kbit/s con la V4.3, con 300 de 300 paquetes recibidos en los dos sentidos: PDR ≥ 99 % con 95 % de confianza. Es la capacidad del canal con la modulación por defecto, el 94 y el 96 % de la cota de Semtech de 19,1 kbit/s. De SF8 en adelante la relación sube hasta el 99 %, porque la separación entre tramas pesa cada vez menos frente al tiempo de aire.
- *Separación entre tramas.* Es constante con el SF: 5,9 ms cuando emite la V2 y 3,6 ms cuando emite la V4.3. Es lo que cuesta la interrupción de fin, una vuelta del bucle y cargar los 255 bytes de la trama siguiente por SPI; la diferencia entre modelos sale de la velocidad del microcontrolador y del manejo del FIFO de cada transceptor.
- *Pérdidas sobre la mesa.* Nueve de los doce puntos entregaron el 100 %. Los otros tres perdieron paquetes a −30 dBm, 85 dB por encima de la sensibilidad, así que no es presupuesto de enlace: la V4.3 perdió el primer paquete de SF12, recién reconfigurada; la V2 perdió 29 paquetes repartidos en SF9, sin errores de CRC, y 6 en SF12, cinco de ellos con error de CRC y con el RSSI más alto de toda la prueba, −25,8 dBm. Lo segundo apunta a la saturación del SX1276 con las placas demasiado cerca; lo de SF9 no tiene explicación todavía.

#pagebreak()
== Prueba de mallas <sec-mediciones-actualizacion>

La actualización y la malla se probaron en campo el 30 de noviembre de 2026 sobre la avenida 13 de La Plata, entre Plaza Paso y Plaza Moreno. Cuatro nodos se ubicaron en línea a lo largo de la avenida, de modo que cada uno escuchara solo a los contiguos: `D6D8` (V4.3) en un extremo, con la computadora y el panel, después `F8CD` (V2) y `F604` (V4.3), y `F6F8` (V4.3) en el otro extremo. La @fig-linea-mapa muestra las cuatro posiciones, que cubren 680 m con aproximadamente 200 m entre nodos contiguos. Todos usaron SF9, 500 kHz, CR 4/8 y 14 dBm. La prueba quedó registrada en video, y de esa grabación salen los valores y las imágenes de esta sección.

#figure(
  caption: [Posiciones de los cuatro nodos sobre la avenida 13, desde Plaza Paso (arriba a la izquierda) hasta Plaza Moreno. Imagen satelital de Google Maps.],
  image("../fotos/malla-mapa.png", width: 60%),
) <fig-linea-mapa>

La @fig-linea-grafo muestra el grafo de conexiones que armó el panel. De `F8CD`, su único vecino, el nodo conectado se entera por los #msg("HELLO"), mientras que `F604` y `F6F8` figuran por sus respuestas de estado, que volvieron a través de uno y de dos nodos intermedios. El RSSI del sentido más débil de cada enlace fue de −117, −109 y −102 dBm.

#figure(
  caption: [Grafo de conexiones de la prueba en línea, con `D6D8` conectado al panel. El punto rojo marca una falla de la VM.],
  image("../fotos/line_test_connection_graph.jpg", width: 80%),
) <fig-linea-grafo>

=== Latencia según la cantidad de saltos (M4)

El pedido de estado dirigido a cada nodo dio los RTT de la @tabla-linea-rtt, que el panel mostró como en la @fig-linea-rtt. Cada salto agrega entre 190 y 210 ms, que corresponden casi por completo al tiempo de aire del pedido y de la respuesta con esta modulación, de unos 70 y 110 ms según la fórmula de Semtech. Es una consulta por nodo, sin repeticiones.

#grid(
  columns: (1fr, 1fr),
  column-gutter: 1.2em,
  align: horizon,
  [#figure(caption: [RTT del pedido de estado desde `D6D8`.], {
    tabla(
      columns: (auto, auto, auto, auto),
      align: (left, left, center, right),
      hl,
      table.header([*Nodo*], [*Ruta*], [*Saltos*], [*RTT*]),
      hl,
      [`F8CD`],
      [Directa],
      [1],
      [186,9 ms],
      [`F604`],
      [Vía `F8CD`],
      [2],
      [377,0 ms],
      [`F6F8`],
      [Vía `F8CD` y `F604`],
      [3],
      [589,3 ms],
      hl,
    )
  }) <tabla-linea-rtt>],
  [#figure(
    caption: [Los mismos tiempos en la pestaña Red del panel.],
    image("../fotos/line_test_round_trip.jpg", width: 100%),
  ) <fig-linea-rtt>],
)

=== Distribución y activación

Desde `D6D8` se cargaron varias imágenes de un solo fragmento, de 107 y de 158 bytes. Cada una llegó a los cuatro nodos de vecino en vecino, sin otra intervención, y mientras `F604` y `F6F8` no la anunciaban como disponible el panel mantuvo bloqueada la orden de activar. Con la última, la versión 1796076099, la orden se dio en `D6D8` (@fig-linea-actualizacion) y menos de un minuto después la respuesta de estado de `F6F8`, a tres saltos, la informaba como versión activa (@fig-linea-activa).

#figure(
  caption: [Pestaña Actualización después de la orden de activar: `D6D8` ya ejecuta la versión nueva y los demás nodos la tienen disponible.],
  image("../fotos/line_test_update_state.jpg", width: 80%),
) <fig-linea-actualizacion>

#figure(
  caption: [Estado de `F6F8`, a tres saltos del nodo conectado, con la versión nueva activa y la ruta por la que volvió su respuesta.],
  image("../fotos/line_test_remote_node_active.jpg", width: 80%),
) <fig-linea-activa>

#figure(
  caption: [Nodo `F6F8` con un circuito externo, formado por un pulsador y una resistencia de _pull-up_. El OLED indica que el programa terminó en `HALT`, sin fallar.],
  image("../fotos/line_test_external_circuit.png", width: 80%),
) <fig-linea-circuito>

El programa de esa imagen produce una división por cero. La falla se vio en el OLED del nodo (@fig-linea-oled) y en el grafo de conexiones, que la marcó en `D6D8`, `F8CD` y `F604` con sus respuestas de estado, lo que confirma además que esos nodos ejecutaban el programa nuevo. En `F6F8` el mismo programa no falló, porque divide por el valor que lee de un pin y el circuito externo de la @fig-linea-circuito, con una resistencia de _pull-up_, hace que ese pin lea 1.

Las métricas M1, M2 y M3 de estas actualizaciones no se guardaron, porque el tiempo de la salida no alcanzó para repetir la prueba. Sus valores dependen de los parámetros de radio y de la disposición de los nodos, de modo que los de una sola prueba habrían sido apenas una aproximación. También se intentó probar las disposiciones en estrella y en anillo, pero no se llegó a armarlas, porque resultó muy difícil evitar que los nodos de cada punta de la estrella escucharan algún #msg("HELLO") de otro nodo.

El método de medición de la actualización tiene estos límites, que valen para cualquier resultado:

- El panel conoce la activación de un nodo que no es vecino de un nodo con consola recién con su próxima respuesta de estado, que pide cada 30 s. En esos nodos, M1 tiene hasta 30 s de error.
- M3 y M5 existen solo para los nodos con una computadora conectada, porque los reportes y las salidas del programa no se retransmiten.
- M2 cuenta todos los paquetes, incluidos los #msg("HELLO") y los pedidos de estado, que sin un panel conectado no existirían.
- Dos nodos que completan la imagen con la misma ráfaga la reenvían casi a la vez y sus tramas pueden chocar. Lo que se pierde se recupera con los reportes, a costa de más transmisiones.

== Recursos (M7) <sec-recursos>

La @tabla-recursos indica lo que ocupa el firmware que se entrega, según el reporte del compilador para cada perfil. La partición de la aplicación es la que fija cada perfil de ```txt firmware/sketch.yaml```.

#figure(caption: [Uso de flash y de RAM del firmware, versión 0.2.0.], {
  tabla(
    columns: (auto, auto, auto, auto),
    align: (left, right, right, right),
    hl,
    table.header([*Placa*], [*Flash (bytes)*], [*Partición ocupada*], [*RAM estática (bytes)*]),
    hl,
    [Heltec WiFi LoRa 32 V2],
    [1.151.851],
    [34 %],
    [67.028],
    [Heltec WiFi LoRa 32 V4.3],
    [1.109.419],
    [35 %],
    [66.116],
    hl,
  )
}) <tabla-recursos>

La RAM estática es el 20 % de los 327.680 bytes disponibles en los dos modelos. La memoria libre en ejecución, que el nodo informa en el campo `heap` del evento `status`, no se midió.
