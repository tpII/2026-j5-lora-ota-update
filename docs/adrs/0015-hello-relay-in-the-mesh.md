# Retransmisión del HELLO en la malla

Esta decisión quedó reemplazada por la [ADR 0016](0016-status-request-with-route.md): el HELLO ya no se retransmite, y el estado de los nodos lejanos se pide.

Para que el panel conectado a cualquier nodo conozca el estado de toda la red, el HELLO se retransmite. Es el único mensaje que se retransmite, porque es un paquete de estado. Las imágenes ya avanzan salto a salto con el envío y la activación que disparan los HELLO de los vecinos ([ADR 0010](0010-receiver-driven-repair.md) y [ADR 0011](0011-implicit-activation-without-rollback.md)). Retransmitir sus fragmentos o sus reportes llenaría el canal de ráfagas repetidas. TEST mide un único enlace y ECHO multisalto queda en el [trabajo futuro](../future-work.md). El E1 preveía la retransmisión de todos los paquetes con un contador de saltos (§5.2). Esto es un desvío.

La copia es un tipo de mensaje propio, `RELAYED_HELLO` (`0x04`):
- **Formato:** lleva el cuerpo del HELLO original y conserva su cabecera, es decir, origen, época y secuencia. El nodo que retransmite recalcula la etiqueta con la clave de red.
- **Recepción:** el filtro de repetidos ([ADR 0005](0005-frame-without-hop-count.md)) trata la copia como al original. Cada nodo retransmite una vez cada HELLO o `RELAYED_HELLO` nuevo, después de una espera al azar de hasta 4 tiempos de aire de un `RELAYED_HELLO` con 16 vecinos, y descarta las copias que le llegan después.
- **Lo que hace el receptor:** el tipo le dice que no escuchó al origen.
  - **No toca la tabla de vecinos:** el origen no entra en ella ni renueva su vencimiento, y el receptor descarta el RSSI y el SNR de la trama, que son los del nodo que retransmitió.
  - **No dispara envíos:** una copia nunca dispara una ráfaga, porque el origen no escucha al nodo.
  - **Sí ordena la activación:** "alguien en la red ya ejecuta v" vale igual venga de un vecino o de más lejos, así que la activación se propaga con la inundación y no un salto por HELLO.

El firmware no guarda una tabla de nodos remotos. El panel arma el grafo de conexiones completo con las listas de vecinos de cada HELLO, directo o retransmitido. El bloqueo de la activación abarca a todos los nodos del grafo.

## Opciones consideradas

- **Un campo de cabecera con el último nodo que emitió cada trama:** sirve para todos los tipos, pero suma 2 bytes de aire a cada paquete y cambia los tiempos de aire de las mediciones del E2.
- **Reusar el campo destino** para marcar al nodo que retransmitió: rompe el significado de destino.
- **Llevar en la copia el identificador del nodo que retransmite:** el panel no lo necesita, porque el grafo sale de las listas de vecinos, y la cadena de retransmisores solo mostraría el camino de la primera copia.
- **Supresión por contador**, es decir, cancelar la retransmisión al escuchar otras copias del mismo HELLO:
  - Falla en la línea A-B-C-D con B-E y C-E: si E retransmite el HELLO de A antes que C, C cancela y D no lo recibe.
  - Subir el umbral no lo corrige.
- **Autopoda por conocimiento de vecinos:** C cancela solo si cada uno de sus vecinos es vecino de algún nodo que C escuchó retransmitir. Exige guardar las listas de vecinos de cada vecino y el identificador del que retransmite, y con 3 o 4 nodos ahorra una o dos transmisiones por HELLO. Queda en el [trabajo futuro](../future-work.md).
- **Un comando de consola que active la retransmisión:** un nodo que la dejara apagada partiría la red sin que el panel lo note desde otro nodo.

## Consecuencias

- **Costo en el canal:**
  - Cada HELLO cuesta una transmisión por nodo: con N nodos, N² cada 10 s.
  - Con dos nodos se duplica el aire del HELLO, de un 0,4 % del canal a un 0,8 % en 500 kHz y SF7 (unos 19 ms por HELLO), porque cada nodo retransmite el HELLO del otro y el origen descarta la copia que le vuelve.
- **Lo que corta la inundación:** sin contador de saltos ni poda, solo el filtro de repetidos la corta.
  - El filtro compara las épocas en aritmética módulo 2⁸, porque una copia de una época anterior que llega tarde se volvería a aceptar y a retransmitir.
  - Un origen del que no se acepta nada en 60 s se olvida, para que un nodo que perdió su época vuelva a escucharse.
- **Los HELLO propios:** un nodo reconoce los suyos cuando otro se los devuelve retransmitidos. Recuerda la época y la secuencia de sus últimos cuatro HELLO y descarta esas copias sin emitir `id_conflict`.
- **Durante las mediciones:** durante una corrida o un `presence off` el nodo no retransmite, para dejar el canal libre de mediciones ([ADR 0007](0007-operator-hello-hold-with-expiry.md)). Los nodos que solo se ven a través de él desaparecen del panel mientras dura la prueba.
- **Durante las ráfagas:** las copias esperan a que termine la ráfaga que el nodo envía o recibe, y salen después de sus reportes y fragmentos. Como no se distingue un HELLO periódico de uno por cambio de versión, una activación por `RELAYED_HELLO` puede demorarse lo que dura una ráfaga.
- **Versiones:** la versión del protocolo pasa a 3 y la de la consola también. La consola suma:
  - el evento `relayed_hello`;
  - el tipo `relayed_hello` en `tx`, con el campo `src`;
  - la causa `relayed_hello` en `activation`.
