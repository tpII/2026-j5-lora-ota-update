# Trama sin contador de saltos y con la versión del protocolo dentro del HMAC

Cada trama lleva una cabecera de 8 bytes (tipo, origen, destino, época y secuencia) y termina con una etiqueta de 8 bytes: el comienzo del HMAC-SHA256 calculado con la clave de red. La época es un contador que el nodo guarda en NVS y que aumenta en cada arranque y cada vez que la secuencia da la vuelta. A diferencia de lo que el E1 preveía para la malla (§5.2), la trama no tiene un contador de saltos: cada nodo recuerda, por origen, la última época y la última secuencia vistas, y con eso decide si un paquete es nuevo o repetido. En la malla solo se retransmiten los pedidos de estado y sus respuestas, que llevan la ruta en el cuerpo ([ADR 0016](0016-status-request-with-route.md)).

La versión del protocolo no ocupa lugar en la trama porque entra en el cálculo del HMAC. Un paquete armado con otra versión del protocolo falla la autenticación y se descarta como cualquier tráfico ajeno.

## Opciones consideradas

- Un byte de saltos restantes, como preveía el E1.
- Un byte de versión en la cabecera: hace explícita la incompatibilidad, pero cuesta un byte de aire en cada paquete.

## Consecuencias

- El cuerpo admite hasta 239 bytes (255 − 16).
- La trama sigue sin contador de saltos. Cada retransmisión de un pedido de estado o de su respuesta es una trama nueva del nodo que la emite, así que este filtro no la corta: la cortan la ruta que lleva el cuerpo, de un largo máximo, y los pedidos que cada nodo recuerda haber atendido ([ADR 0016](0016-status-request-with-route.md)).
- Un paquete que llega después de otro posterior del mismo origen se toma como repetido, aunque no se haya visto antes.
