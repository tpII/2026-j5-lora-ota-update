# Trabajo futuro

Ideas y tareas que se postergaron a propósito, cada una con la decisión que la originó.

## Pedido de estado en redes grandes

El pedido de estado ([ADR 0016](adrs/0016-status-request-with-route.md)) no se probó con más de cinco nodos. Para una red más grande quedan estas ideas:

- Que un nodo de la ruta junte en una sola trama las respuestas que tiene en espera, en lugar de retransmitir una por una. Cerca del nodo que pide pasan las respuestas de toda la red.
- Que el panel elija otra ruta cuando un nodo no responde. La respuesta vuelve por el camino de la primera copia del pedido que el nodo escuchó, y un enlace que solo funciona en un sentido la pierde siempre. Con las listas de vecinos de las demás respuestas, el panel puede armar una ruta distinta para un pedido a ese nodo.
- Escuchar el canal antes de transmitir, con la detección de actividad de canal de RadioLib (`scanChannel()`), además de la espera al azar.
- Un pedido con el largo del cuerpo a elección, como el del ECHO, para medir M4 en varios saltos con tramas de distinto tamaño. Hoy el pedido a un nodo mide la latencia con el largo que tengan el pedido y la respuesta.

## Supresión de envíos en la malla

Con tres o más nodos, varios nodos pueden responder a la vez al mismo HELLO, y los que completan una imagen con la misma ráfaga la reenvían casi juntos ([ADR 0010](adrs/0010-receiver-driven-repair.md)). La idea es que cada nodo espere un tiempo aleatorio, proporcional al tiempo de aire de un fragmento, y cancele el envío si en ese lapso escucha fragmentos de la misma versión enviados por otro nodo. El HELLO del vecino que siga sin la imagen vuelve a disparar el envío. Una variante más fina no cancela si el nodo que transmite no figura en la lista de vecinos del que necesita la imagen, a costa de guardar las listas de vecinos de cada vecino. La detección de actividad de canal de RadioLib (`scanChannel()`) puede sumarse para escuchar el canal antes de transmitir.

## Conflictos de versión (RF6)

Hoy no se detectan dos imágenes distintas con la misma versión ([ADR 0010](adrs/0010-receiver-driven-repair.md)). Con la hora Unix como versión, solo aparecen si dos operadores cargan programas distintos en el mismo segundo o si la versión se edita a mano. La idea es una etiqueta de 2 bytes, el comienzo del SHA-256 de la imagen, en cada fragmento y en el HELLO junto a la versión disponible. El receptor no mezclaría imágenes, y el panel podría marcar el conflicto y bloquear la activación.

## Resultados de la VM desde cualquier nodo

El RF1 pide que los resultados de cada nodo se vean desde una computadora conectada a cualquier nodo, y el RF8 y M5 piden compararlos con el intérprete de referencia según el programa y la versión que cada nodo tiene activos. Hoy los `PRINT` salen solo por la consola y el OLED del nodo que ejecuta el programa. El E1 los ponía en el HELLO, pero el HELLO tiene que seguir siendo corto ([ADR 0010](adrs/0010-receiver-driven-repair.md)) y un programa puede ejecutar hasta diez `PRINT` por segundo. Las fallas ya viajan en el byte de estado de la VM de la respuesta de estado ([ADR 0011](adrs/0011-implicit-activation-without-rollback.md)). Cada resultado que viaje por LoRa tiene que indicar la versión activa y el número de salida que lo produjeron. Quedan por discutir estas opciones:

- Un mensaje propio cada tanto con las últimas salidas y sus números, sin reparación: se pierde con la misma probabilidad que cualquier otro paquete, pero el número de salida muestra qué faltó.
- El estado de la VM cada tanto: los cuatro registros, el PC, la pila de retorno con su profundidad y el número de salida, 39 bytes. Como la VM es determinista, el panel puede seguir la ejecución desde ese estado y compararla con la que el nodo informe después.
- Sumar las últimas salidas, con sus números, al estado que lleva la respuesta de un pedido de estado ([ADR 0016](adrs/0016-status-request-with-route.md)): el pedido entre nodos ya existe y el panel elige cuándo pagarlo, pero entre un pedido y el siguiente se pierden las salidas que no entran en la respuesta.

## Pérdida según el tamaño del fragmento

Las PDR de campo del E2 se midieron con tramas de 20 bytes, y la prueba de capacidad con tramas de 255 bytes se hizo sobre la mesa ([ADR 0009](adrs/0009-self-describing-fragments.md)). Falta una salida a campo que compare, en un mismo punto y con señal débil, la pérdida de fragmentos de 231 bytes y de 32 a 64 bytes, con el parámetro de consola del tamaño del fragmento. El resultado define el tamaño por defecto y si conviene ajustarlo según la modulación.

## Restricciones regulatorias en el firmware

Después de las pruebas de radio, el firmware debería hacer cumplir la Res. ENACOM 4653/2019 ([ADR 0004](adrs/0004-only-500-khz-channels-on-air.md)). La idea es un parámetro que indique si el nodo tiene antena o carga. Con antena, el firmware rechazaría 125 y 250 kHz y limitaría la potencia a unos 26 dBm.
