# Trabajo futuro

Ideas y tareas que se postergaron a propósito, cada una con la decisión que la originó.

## Poda de la retransmisión del HELLO

Hoy cada nodo retransmite cada HELLO una vez ([ADR 0015](adrs/0015-hello-relay-in-the-mesh.md)): con N nodos son N² transmisiones por período, que con 3 o 4 nodos no pesan. En una malla más grande conviene que un nodo cancele la retransmisión cuando ya no le aporta nada a ninguno de sus vecinos. Un contador de copias escuchadas no alcanza. En la línea A-B-C-D, con E vecino de B y de C, si E retransmite el HELLO de A antes que C, C cancelaría y D nunca lo recibiría. La regla que sirve es la autopoda: C cancela solo si cada uno de sus vecinos es vecino de algún nodo que C escuchó retransmitir esa copia, o es uno de esos nodos. En el ejemplo, B y E cubren {A, B, C, E}, falta D y C retransmite, así que ese caso sirve de prueba. Hacen falta las listas de vecinos de cada vecino, que llegan en los HELLO directos, unos 512 bytes, y el identificador del nodo que retransmitió cada copia, 2 bytes más en el `RELAYED_HELLO`. Con una tabla vieja puede cancelar de más, y el HELLO siguiente lo repara.

## ECHO en varios saltos

El E1 prevé medir M4 según la cantidad de saltos. Hoy el ECHO no se retransmite: mide un único enlace. Un ECHO multisalto necesita una regla de retransmisión propia, dirigida a un destino, y una forma de contar los saltos, porque la trama no tiene contador ([ADR 0005](adrs/0005-frame-without-hop-count.md)).

## Supresión de envíos en la malla

Con tres o más nodos, varios nodos pueden responder a la vez al mismo HELLO, y los que completan una imagen con la misma ráfaga la reenvían casi juntos ([ADR 0010](adrs/0010-receiver-driven-repair.md)). La idea es que cada nodo espere un tiempo aleatorio, proporcional al tiempo de aire de un fragmento, y cancele el envío si en ese lapso escucha fragmentos de la misma versión enviados por otro nodo. El HELLO del vecino que siga sin la imagen vuelve a disparar el envío. Una variante más fina no cancela si el nodo que transmite no figura en la lista de vecinos del que necesita la imagen, a costa de guardar las listas de vecinos de cada vecino. La detección de actividad de canal de RadioLib (`scanChannel()`) puede sumarse para escuchar el canal antes de transmitir.

## Conflictos de versión (RF6)

Hoy no se detectan dos imágenes distintas con la misma versión ([ADR 0010](adrs/0010-receiver-driven-repair.md)). Con la hora Unix como versión, solo aparecen si dos operadores cargan programas distintos en el mismo segundo o si la versión se edita a mano. La idea es una etiqueta de 2 bytes, el comienzo del SHA-256 de la imagen, en cada fragmento y en el HELLO junto a la versión disponible. El receptor no mezclaría imágenes, y el panel podría marcar el conflicto y bloquear la activación.

## Resultados de la VM desde cualquier nodo

El RF1 pide que los resultados de cada nodo se vean desde una computadora conectada a cualquier nodo, y el RF8 y M5 piden compararlos con el intérprete de referencia según el programa y la versión que cada nodo tiene activos. Hoy los `PRINT` salen solo por la consola y el OLED del nodo que ejecuta el programa. El E1 los ponía en el HELLO, pero el HELLO tiene que seguir siendo corto ([ADR 0010](adrs/0010-receiver-driven-repair.md)) y un programa puede ejecutar hasta diez `PRINT` por segundo. Las fallas ya viajan en el byte de estado de la VM del HELLO ([ADR 0011](adrs/0011-implicit-activation-without-rollback.md)). Cada resultado que viaje por LoRa tiene que indicar la versión activa y el número de salida que lo produjeron. Quedan por discutir estas opciones:

- Un mensaje propio cada tanto con las últimas salidas y sus números, sin reparación: se pierde con la misma probabilidad que cualquier otro paquete, pero el número de salida muestra qué faltó.
- El estado de la VM cada tanto: los cuatro registros, el PC, la pila de retorno con su profundidad y el número de salida, 39 bytes. Como la VM es determinista, el panel puede seguir la ejecución desde ese estado y compararla con la que el nodo informe después.
- Una consulta del panel a un nodo remoto por LoRa: solo lee, pero suma un mensaje de pedido entre nodos.

## Pérdida según el tamaño del fragmento

Las PDR de campo del E2 se midieron con tramas de 20 bytes, y la prueba de capacidad con tramas de 255 bytes se hizo sobre la mesa ([ADR 0009](adrs/0009-self-describing-fragments.md)). Falta una salida a campo que compare, en un mismo punto y con señal débil, la pérdida de fragmentos de 231 bytes y de 32 a 64 bytes, con el parámetro de consola del tamaño del fragmento. El resultado define el tamaño por defecto y si conviene ajustarlo según la modulación.

## Restricciones regulatorias en el firmware

Después de las pruebas de radio, el firmware debería hacer cumplir la Res. ENACOM 4653/2019 ([ADR 0004](adrs/0004-only-500-khz-channels-on-air.md)). La idea es un parámetro que indique si el nodo tiene antena o carga. Con antena, el firmware rechazaría 125 y 250 kHz y limitaría la potencia a unos 26 dBm.
