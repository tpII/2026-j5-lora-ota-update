# Panel de control

Aplicación web con la que el operador maneja los nodos de la red J5. Se conecta a la consola de cada nodo por USB, con Web Serial, o por WiFi, con un WebSocket contra el punto de acceso del nodo. Muestra el flujo de eventos, los vecinos y los parámetros de radio, pide ecos, transmite corridas, ejecuta la prueba de capacidad y la prueba de comunicación, firma y carga imágenes, ordena su activación y exporta las mediciones con el formato de [`docs/measurement-exports.md`](../docs/measurement-exports.md). Es una aplicación de una sola página, estática e instalable como PWA ([ADR 0003](../docs/adrs/0003-control-panel-as-pwa-over-websocket.md)). El contrato con el firmware está en [`docs/protocol/console.md`](../docs/protocol/console.md).

## Requisitos

- Chrome o Chromium 154 o posterior. Otros navegadores no ofrecen Web Serial ni la opción `targetAddressSpace` del WebSocket.
- Web Serial solo funciona en un contexto seguro: el panel tiene que estar servido por HTTPS o desde `localhost`. Sin Web Serial, el panel lo indica y deja disponible solo la conexión por WiFi.
- Para conectar por WiFi, la computadora se asocia a la red `J5-<id>` del nodo ([ADR 0002](../docs/adrs/0002-wifi-access-point-per-node.md)). La primera vez, el navegador pide el permiso de acceso a la red local, que hay que aceptar.
- Para desarrollar: Vite+ 1.0 (el comando `vp`), que administra Node.js y pnpm.

## Uso

```sh
vp install        # instala las dependencias
vp dev            # servidor de desarrollo en http://localhost:5173
vp build          # compila la versión de producción en dist/
vp preview        # sirve dist/ para probarla
vp test           # corre las pruebas
vp check          # revisa formato, lint y tipos del código TypeScript
vp run typecheck  # revisa los tipos de los componentes Svelte, de vite.config.ts, del service worker y de los scripts de tools/
```

`mise run check:control`, desde la raíz del repositorio, corre además `vp check` sobre los scripts de `tools/`, que están fuera de `control/` y que `tsconfig.tools.json` revisa con los tipos de Node.

El service worker solo se registra en la versión de producción, así que el funcionamiento sin red se prueba con `vp build` y `vp preview`.

## Publicación

El panel se publica en Cloudflare como un Worker con activos estáticos, sin código propio del lado del servidor: Cloudflare sirve los archivos de `dist/` por HTTPS, que es lo que exigen Web Serial y la instalación como PWA ([ADR 0003](../docs/adrs/0003-control-panel-as-pwa-over-websocket.md)). La configuración está en `wrangler.toml` y Wrangler, la herramienta de línea de comandos de Cloudflare, es una dependencia de desarrollo.

```sh
vp exec wrangler login   # una sola vez por computadora: abre el navegador y autoriza la cuenta
vp run deploy            # compila y publica dist/
```

- La primera publicación crea el Worker `lora-control` en la cuenta y lo deja en `https://lora-control.<subdominio>.workers.dev`; Wrangler muestra la dirección al terminar. Las siguientes reemplazan la versión publicada.
- Cualquier otra ruta devuelve `index.html` (`not_found_handling`), así un enlace a una ruta vieja sigue abriendo el panel.
- Un dominio propio se agrega desde el panel de Cloudflare, en la configuración del Worker, o con `routes` en `wrangler.toml`.
- Antes de publicar conviene correr `vp test`, `vp check` y `vp run typecheck`, que el script no ejecuta.
- El plan gratuito de Workers sirve activos estáticos sin límite de tráfico.

Como alternativa, Cloudflare puede compilar y publicar desde el repositorio en cada _push_ (Workers Builds). En ese caso, el directorio raíz es `control`, el comando de compilación es `pnpm build` y el de publicación es `pnpm exec wrangler deploy`.

## Funcionamiento sin red

El panel tiene que abrir aunque la computadora esté asociada al punto de acceso de un nodo y no tenga internet. El service worker de `src/service-worker.ts` usa Workbox:

- Al instalarse guarda la página, los archivos de `assets/`, el manifiesto y los íconos de esa compilación. vite-plugin-pwa escribe esa lista en el service worker al compilarlo.
- Cada navegación va primero a la red, con un plazo de 3 s. Si la red falla o no responde a tiempo, entrega la página guardada. Así, siempre que el servidor esté al alcance, el panel muestra la última versión.
- Los demás archivos guardados salen de la caché. Una compilación nueva trae otro service worker, que reemplaza todo lo guardado la primera vez que el panel se abre con red.
- Las conexiones WebSocket y los pedidos a otros orígenes no pasan por el service worker.

## Secciones

- **Nodos conectados**: una fila con desplazamiento horizontal, con una caja chica por conexión: la foto de la placa, el identificador, el modelo, el transporte y el estado de la conexión. Al final de la fila, una caja punteada con el signo + abre una conexión nueva por USB o por WiFi. Un clic en una caja elige ese nodo; el panel elige solo el nodo de cada conexión nueva. Al abrir una conexión, el panel envía `status` para conocer el identificador del nodo. Por USB envía antes una línea vacía, que termina el texto que el puerto le haya devuelto al nodo mientras se abría ([consola](../docs/protocol/console.md), «Comandos»).
- **Grafo de conexiones**: debajo de la fila, sobre el fondo de la página, el grafo con los nodos acomodados por fuerzas (d3-force): los enlaces atraen, los nodos se repelen y un enlace es más largo cuanto más débil es su RSSI. Un nodo conectado al panel es un cuadrado redondeado, uno que solo se escucha por la radio es un círculo, uno que solo se conoce por una respuesta de estado es un círculo con el borde punteado y el nodo elegido es el cuadrado más grande y brillante; cada uno lleva marcas para una versión disponible sin activar o una falla de la VM, y cada enlace, la RSSI del sentido más débil, punteado si falta un sentido. Al pasar el mouse sobre un nodo o un enlace, o al llegar a él con el teclado, el panel muestra la foto de la placa, sus versiones, el estado de la VM, cómo se escucha con el nodo elegido y, en un nodo conocido por una respuesta de estado, la ruta por la que volvió esa respuesta. El HELLO de un vecino trae solo sus versiones: la placa y el estado de la VM de un nodo sin consola llegan con su respuesta de estado y, hasta entonces, el panel muestra «Placa desconocida» y «sin datos». Arrastrar un nodo, o moverlo con las flechas, lo fija donde se suelta, para copiar la disposición física de las placas; el panel guarda esas posiciones en el navegador. Doble clic o Supr suelta un nodo y «Soltar todos los nodos», todos. Un clic en otro nodo conectado lo elige.
- **Nodo elegido**: debajo del grafo, el detalle del nodo elegido: época, firmware, radio, WiFi, HELLO, contadores, versiones, corridas en curso, la clave del operador con que verifica y el último error con su detalle, con los botones para consultar el estado, encender o apagar el WiFi y desconectar. Es el único lugar con esos datos y con «Consultar estado» de un nodo; junto al grafo, «Consultar estado de todos» lo pide a todos los nodos conectados.
  Debajo del nodo elegido, cinco pestañas. Salvo «Enviar a» en Flujo de eventos, ninguna tiene un selector de nodo propio: toda acción va al nodo elegido en la fila o en el grafo. Red, Actualización, la columna «En el nodo» de Programa y cada prueba de Mediciones lo nombran; si no está conectado o todavía no se identificó, lo avisan y deshabilitan sus acciones. Una prueba o una serie ya empezada sigue en su nodo aunque se elija otro, y su orden de detener va a ese nodo. Las pestañas ocultas quedan montadas, así que conservan lo que se escribió en ellas. La pestaña inicial es Red.

- **Red**: la preparación de cada sesión.
  - **Radio del nodo elegido**: el formulario validado con los rangos de [`docs/protocol/radio.md`](../docs/protocol/radio.md) y del modelo de placa, con las advertencias de la [ADR 0004](../docs/adrs/0004-only-500-khz-channels-on-air.md). Debajo, cada uno de los demás nodos identificados figura con «mismo canal» o «canal distinto», y en el segundo caso con los campos que difieren; «Copiar el canal a los demás nodos» los iguala, sin tocar la potencia. El selector del LNA de la V4.3 muestra el modo que informa el nodo pero está deshabilitado, porque con el LNA activo una señal fuerte puede dañar el SX1262; el modo solo se cambia desde la consola, con `radio lna`.
  - **Estado de la red**: los pedidos de estado del nodo elegido ([ADR 0016](../docs/adrs/0016-status-request-with-route.md)). Con «Pedir el estado de la red cada 30 s» marcado, que es el valor inicial, el panel envía `status_request` al nodo elegido cuando se lo elige o se identifica y después cada 30 s; «Pedir ahora» lo envía en el momento. Responden todos los nodos, los vecinos sin intermediarios. La tabla lista los vecinos del nodo, hayan respondido o no, y los demás nodos que respondieron algún pedido, ordenados por cantidad de saltos: la placa, la versión activa, la versión disponible y el estado de la VM de cada uno, la ruta por la que volvió la última respuesta, los saltos, hace cuánto llegó y el tiempo de ida y vuelta de la última consulta. De un vecino que todavía no respondió se conocen solo las versiones, por su HELLO. La tabla lista también los nodos que nunca respondieron pero que otro nodo nombra entre sus vecinos, sin datos y con la ruta a través de ese nodo, para poder consultarlos. «Consultar» envía `status_request <id> <intermedios>` a ese nodo por esa ruta, que mide el tiempo de ida y vuelta según la cantidad de saltos (M4); mientras el nodo espera la respuesta, el panel no envía otra consulta, y si vence el plazo la fila indica «sin respuesta».
  - **Vecinos**: lo que cada nodo sabe de sus vecinos a partir de `hello` y `neighbor`: la calidad del enlace y las versiones. La placa, los paquetes transmitidos, el estado de la VM y cómo escucha cada vecino a los suyos salen de su última `status_reply`; sin ella, la fila muestra «—» y «sin datos». La tabla del nodo elegido va primero; cada fila suya tiene un botón «Eco» que lleva ese vecino al eco.
  - **Eco con un vecino**: ecos sueltos o en serie desde el nodo elegido, con el RTT y la calidad en los dos sentidos.
- **Programa**: un único editor del programa y, al lado, el programa en la computadora y en el nodo, para comparar las salidas esperadas con las informadas (M5).
  - **En la computadora**: el intérprete de referencia, que ejecuta el programa del editor sin fin, con las esperas del nodo, o paso por paso.
  - **En el nodo**: el estado de la VM del nodo elegido, la carga de registros con `load_registers` y las salidas de cada PRINT. Los programas no se cargan desde acá: llegan como imágenes firmadas, desde Actualización.
- **Actualización**: todo el ciclo de una imagen ([imagen](../docs/protocol/image.md), [ADR 0011](../docs/adrs/0011-implicit-activation-without-rollback.md)), con el nodo elegido como nodo origen:
  - **Clave del operador**: carga la clave privada Ed25519 desde un archivo PEM con formato PKCS#8, usa el par por defecto, que el panel trae incluido, o genera un par nuevo. La clave queda solo en la memoria de la pestaña del navegador y el panel indica si es la del par por defecto; con una clave cargada, la tarjeta se pliega en una línea. De un par generado muestra la clave pública, la línea de `firmware/build_opt.h` que la compila y un botón para descargar la clave privada, que no se guarda en ningún otro lado. Si el nodo informa en `boot` una clave del operador distinta de la cargada, el panel avisa que va a rechazar la firma, pero no impide la carga, para poder probar el rechazo.
  - **Firmar y cargar una imagen**: muestra un resumen del programa del editor de Programa (bytes, instrucciones y problemas), con un botón para editarlo allá, lo firma con la versión indicada y envía `load_image`. Propone como versión la hora Unix UTC en segundos y no deja firmar una versión que no sea mayor que la disponible del nodo; avisa si algún nodo del grafo ya tiene una mayor o si la versión supera la hora de la computadora. La próxima versión es la misma para la carga y para la reversión. También fija y consulta el tamaño de fragmento con `fragment_size`. La línea «Última carga» indica si el nodo aceptó la imagen o el error con que la rechazó.
  - **Activación**: envía `activate <versión>` al nodo elegido. Propone la versión disponible más alta que algún nodo todavía no activó y habilita la orden solo cuando todos los nodos del grafo de conexiones la anuncian como disponible; si no, lista los que la bloquean y por qué. La activación forzada del RF5 envía la orden igual, desde un recuadro aparte y después de una confirmación que nombra los nodos que todavía no la tienen.
  - **Estado de la actualización**: cada nodo con su fuente (consola, HELLO de un vecino, respuesta de estado, con su ruta, o solo la lista de vecinos de otro nodo), la versión activa, la versión disponible, la recepción en curso de los nodos conectados y el estado de la VM; cada enlace con la RSSI y la SNR en los dos sentidos; y la actividad reciente de la transferencia en los nodos conectados: ráfagas, reportes, imágenes, rechazos y activaciones.
  - **Reversión**: pide el programa activo con `program` y lo vuelve a firmar con la próxima versión, igual que cualquier imagen que el panel firmó desde que se abrió. Cualquiera de esos programas también se puede llevar al editor de Programa, desensamblado.
  - **Métricas de la actualización**: M1, con su distribución y su activación, M2 y M3 de cada imagen cargada desde que se descartó el registro, recalculadas cuando llegan eventos o comandos nuevos mientras la pestaña está a la vista, y su exportación a `<AAAA-MM-DD>-update-<NN>/`.
- **Mediciones**: las pruebas de radio y su exportación. Arriba, la nota de la ADR 0004 y el selector de la prueba, que marca la que está en curso:
  - **Barrido de potencia**: corridas manuales con el nodo elegido como emisor y un selector de su potencia en la antena. Cada paso del barrido es una corrida.
  - **Prueba de capacidad**: con el nodo elegido como emisor y el receptor que se elige, recorre una matriz de modulaciones y largos, con pausa, reanudación, avance y tiempo restante estimado. Por defecto mide de SF7 a SF12 a 500 kHz, CR 4/5, 239 bytes y 300 paquetes por punto.
  - **Prueba de comunicación**: para el campo, con un operador en cada nodo y cada uno conectado al suyo. Los operadores acuerdan el SF, el ancho de banda y la tasa de código, y cada uno elige un modo:
    - **Receptor**: se activa antes de empezar y se desactiva al terminar. Al activarlo, el nodo suspende sus HELLO y aplica la modulación acordada; mientras está activo, el panel registra los ecos que responde, con la RSSI y la SNR de cada pedido. Al desactivarlo, el nodo vuelve a la modulación anterior y reanuda los HELLO.
    - **Emisor**: suspende sus HELLO, aplica la misma modulación, pide al vecino ecos de 4 bytes (100 por defecto) y al final vuelve a su modulación y reanuda los HELLO, aunque la prueba se detenga o falle. Muestra la RSSI y la SNR de ida y de vuelta, la entrega, el RTT y los bits útiles.

    Cada modo exporta sus métricas desde sus resultados, en una carpeta propia.

  Al pie del barrido y de la prueba de capacidad, las corridas registradas de los nodos conectados. Abajo de todo, la ficha de la medición y el registro: los nodos que participaron, que se pueden excluir, la exportación de la prueba elegida, la exportación de todos los eventos del registro a `<AAAA-MM-DD>-events-<NN>/`, que sirve en una computadora que solo escucha, y el botón para descartar el registro. La ficha es una sola para todas las exportaciones del panel, incluidas las de la prueba de comunicación y las de la actualización, y conserva sus valores. Con la API File System Access, el panel pide la carpeta `measurements/` y crea dentro la subcarpeta con el número siguiente; sin ella, descarga los archivos.

- **Flujo de eventos**: las líneas de todos los nodos, con filtros por nodo, incluido «El nodo elegido», y por tipo de línea, incluido «Todo salvo depuración». El JSON de los eventos aparece coloreado y el texto de depuración, atenuado. En pantallas de menos de 768 píxeles de ancho, como la de un celular, la hora, el nodo y el tipo de cada línea van en un renglón y el contenido en el de abajo. Desde esta pestaña también se envían comandos sueltos; el destino sigue al nodo elegido mientras no se cambie a mano, y si el nodo elegido no tiene la consola abierta, va a la primera conexión abierta.

## Estructura

```
src/
├── main.ts                          punto de entrada
├── simulation.ts                    punto de entrada de la compilación simulada (simulation.html), para las capturas
├── App.svelte                       raíz de la interfaz, con las pestañas
├── app.css                          estilos globales y Tailwind
├── service-worker.ts                service worker, que compila vite-plugin-pwa
└── lib/                             el resto del código, importado con el alias $lib
    ├── protocol/                    contrato del protocolo, generado desde firmware/protocol/contract.json
    ├── console/                     eventos, tabla de comandos y lectura de líneas de la consola
    ├── commands/                    constructores de los comandos, que validan sus argumentos
    ├── transports/                  Web Serial y WebSocket detrás de una misma interfaz
    ├── nodes/                       partes del estado de cada nodo, tabla de vecinos, nodos remotos, calendario del pedido de estado y envío de comandos con confirmación
    ├── node-session/                conexión, estado compuesto de cada nodo, vista de una conexión y grafo de conexiones
    ├── image/                       formato, firma, verificación y controles previos a la carga de las imágenes
    ├── radio/                       parámetros de radio, tiempo de aire y advertencias de potencia
    ├── vm/                          ensamblador, desensamblador, intérprete de referencia y fallas de la VM
    ├── update/                      carga, activación, registro de los comandos, métricas y exportación de las actualizaciones
    ├── measurements/                corridas, pruebas de capacidad y de comunicación, eco, registro de eventos y exportación
    ├── state/                       estado reactivo del panel (.svelte.ts), pedidos de estado y regla de una prueba de radio a la vez
    ├── components/                  componentes Svelte; sections/ tiene las pestañas y sus partes
    ├── utils/                       formato de valores, motivos de error, reloj y utilidades
    └── testing/                     sesiones de consola escritas a mano y nodo simulado para las pruebas
public/                              íconos
```

La lógica vive en módulos de TypeScript con sus pruebas al lado (`*.test.ts`); los componentes solo presentan el estado. Svelte aparece fuera de los componentes solo en el estado reactivo, en los módulos `.svelte.ts`: el panel y sus sesiones en `state/`, y en `update/` el flujo de la actualización, la sesión de firma y el registro de los comandos de actualización. Los textos de un solo componente o de una sola función viven junto a ellos. `$lib` apunta a `src/lib/`, como en SvelteKit, y está declarado en `vite.config.ts` y en `tsconfig.app.json`. El service worker corre en otro ámbito global, así que no lo revisa `tsconfig.app.json` sino `tsconfig.worker.json`, con los tipos de WebWorker.

## Dependencias

- Svelte 5 para la interfaz y Tailwind 4 para los estilos.
- Zod describe cada evento de la consola una sola vez, como esquema, en `lib/console/console-event.ts`; los tipos de TypeScript se infieren de esos esquemas. El panel importa la variante `zod/mini`, de la que el empaquetador conserva solo lo que se usa.
- vite-plugin-pwa y Workbox generan el manifiesto y el service worker. El manifiesto está en `vite.config.ts`.
- Shiki colorea el JSON del flujo de eventos, en `lib/console/console-line-highlighter.ts`. Se cargan solo la gramática de JSON y el tema propio `j5-neon`, con los colores del panel. La gramática viene precompilada (`@shikijs/langs-precompiled`), con sus expresiones regulares ya escritas para JavaScript, así que el motor que la ejecuta no necesita WebAssembly ni el conversor de expresiones de Oniguruma: el resaltador arranca en forma sincrónica y suma unos 39 KB comprimidos al panel. Cada línea coloreada se guarda en una caché, así que solo se procesan las líneas nuevas.
- `@types/w3c-web-serial` y `@types/wicg-file-system-access` declaran Web Serial y el selector de carpetas de File System Access, que la biblioteca DOM de TypeScript todavía no incluye. `tsconfig.app.json` los incluye en `types`.

## Criterios ante huecos del contrato

- Un receptor que no oye ningún paquete de una corrida nunca la abre, así que no emite `run_end`. Si ese nodo estaba conectado al panel y escuchaba en el canal del emisor, el panel cierra la recepción con cero paquetes, PDR 0 y motivo `timeout` una vez que vence el plazo del receptor. La prueba de capacidad hace lo mismo al terminar cada punto.
- El firmware abre una recepción con su primer paquete, así que `run_end` siempre trae valores en `rssi_avg`, `rssi_min`, `rssi_max` y `snr_avg`. En una recepción que el panel cierra sin paquetes, esas columnas de `summary.csv` quedan vacías.
- Una línea que empieza con `{` pero no es JSON válido se toma como texto de depuración. Un objeto JSON con un evento desconocido o con campos inválidos se muestra como objeto no reconocido, con la descripción del primer campo que no cumple el contrato, y se exporta igual. Los motivos de `error` que el panel no conoce se aceptan.
- Los campos numéricos aceptan cualquier número finito, con decimales o sin ellos: el firmware escribe un valor entero sin decimales, por ejemplo `-35`. Un campo opcional que llega en `null` se toma como ausente.
- Cada línea de `events.jsonl` es el texto exacto que emitió el firmware con `node` y `host_time` agregados al final.
- En `metadata.json`, `operators` es un texto libre y `date` lleva el desplazamiento horario de la computadora.
- El número `<NN>` de una exportación es el siguiente al mayor que ya existe para esa fecha y esa prueba.
- La prueba de capacidad envía a los dos nodos la frecuencia, la modulación, el preámbulo y la palabra de sincronismo de cada punto; la potencia y el LNA quedan como estén.
- La prueba de comunicación cambia solo el SF, el ancho de banda y la tasa de código. La frecuencia, el preámbulo y la palabra de sincronismo tienen que coincidir en los dos nodos, como en la red. Al terminar, cada modo devuelve a su nodo la modulación que informaba al empezar.
- En el emisor, la suspensión de los HELLO dura lo que tardaría la serie si se perdieran todos los ecos, más un minuto. En el receptor dura lo más que admite el firmware (`timings.maximumPresenceHoldSeconds` del contrato) y el panel la renueva a la mitad de ese plazo mientras el modo siga activo. Si el panel pierde la conexión, los HELLO vuelven solos al vencer el plazo, pero la modulación de prueba queda hasta que se cambie desde la pestaña Red o se reinicie el nodo.
- El panel cuenta como actualización cada versión que un nodo acepta con `load_image`, es decir, cuando la consola de ese nodo responde con su evento `image` de la versión con `via` en `"console"`. M1 empieza en el primer `load_image` aceptado; un `load_image` rechazado no crea una actualización, aunque queda en `commands` de `metadata.json`. Descartar el registro de mediciones también olvida esos comandos.
- Una actualización termina con el primer `load_image` aceptado de otra versión. Sus nodos son los que nombran los eventos hasta que converge, sin los que nadie escuchó en los 60 s anteriores ni los nodos remotos sin respuesta de estado en los 100 s anteriores, como en el grafo de conexiones; un nodo que aparece después no la reabre. M2 toma los contadores `tx` de `status_reply` y, en un nodo conectado, también de `status`, con cada `boot` como un contador en 0; `hello` y `neighbor` no traen contador. Reconoce un reinicio por el cambio de época y, como `status_reply` no trae la época, por un contador menor que el anterior. Sin un contador de cada nodo antes y después de la actualización no hay total: el de un nodo conectado sale de «Consultar estado» y el de los demás, del pedido de estado.
- La orden de activación se habilita con el grafo de conexiones del momento: un nodo vecino que nadie escuchó en los últimos 60 s sale del grafo y deja de bloquearla, salvo que haya respondido un pedido de estado en los últimos 100 s. Un nodo que solo aparece en la lista de vecinos de otro no tiene versiones conocidas y la bloquea. Con los pedidos de estado ([ADR 0016](../docs/adrs/0016-status-request-with-route.md)), los nodos que no son vecinos de ningún nodo conectado llegan con sus versiones y bloquean solo si les falta la imagen. De un vecino valen las versiones de su HELLO, que sale apenas cambian, y no las de su respuesta. Un nodo remoto sale del grafo a los 100 s sin `status_reply`: tres períodos del pedido automático más 10 s para que lleguen las respuestas. Con el pedido automático desmarcado, los nodos remotos salen del grafo a los 100 s del último pedido y dejan de bloquear la orden.
- El pedido de estado automático va solo al nodo elegido y espera mientras hay una prueba de radio en curso en el panel, mientras ese nodo envía o recibe una corrida y mientras tiene los HELLO suspendidos: el nodo respondería `busy` y el pedido con sus respuestas ocuparía el canal de la medición. «Pedir ahora» y «Consultar» quedan deshabilitados por los mismos motivos.
- El nodo no informa el número de sus pedidos de estado, así que el panel reconoce la respuesta a una consulta por el nodo que responde y por su `rtt`, que solo trae la respuesta al pedido dirigido pendiente. La espera termina con esa respuesta, con `status_lost`, con un `error` del comando o con el arranque del nodo.
- La versión 0 no tiene imagen, así que la reversión al programa de fábrica no es posible; el panel lo indica y sugiere cargar un programa con solo HALT.
- El panel no puede saber si el vecino está en modo receptor: si no lo está, o usa otra modulación, todos los ecos se pierden.

## Pruebas

Las pruebas no necesitan placas. Usan sesiones de consola escritas a mano en el formato del contrato, cuyos campos se comparan con las líneas que escribe el firmware en sus pruebas (`firmware/protocol/test-vectors/firmware-console-lines.jsonl`), y un par de nodos simulados que despachan los comandos con la misma tabla del contrato que el firmware. Las pruebas de los nodos simulados comparan con ese mismo archivo los campos de cada evento que escriben y el texto de los errores que responden; el resto de los valores de sus eventos no se compara con el firmware. Cubren el análisis de líneas, el estado derivado de cada nodo, los resúmenes de corridas, la prueba de capacidad completa, la firma de imágenes contra el vector de prueba de OpenSSL, una actualización escrita a mano con su reparación y su activación, el grafo de conexiones, las métricas M1 a M3 y su exportación, el desensamblador, la exportación y los dos transportes.
