<script lang="ts">
  import { hasVirtualMachineTrouble } from "$lib/node-session/connection-graph.ts";
  import { describeRelays } from "$lib/node-session/connection-graph-descriptions.ts";
  import {
    REMOTE_NODE_EXPIRY_MILLISECONDS,
    STATUS_REQUEST_OBSTACLE_MESSAGES,
    STATUS_REQUEST_PERIOD_MILLISECONDS,
  } from "$lib/nodes/status-request-schedule.ts";
  import { listStatusRequestTargets, type StatusRequestTarget } from "$lib/nodes/status-request-targets.ts";
  import { formatDuration, formatImageVersion, formatMicrosecondsAsMilliseconds } from "$lib/utils/format.ts";
  import { VM_FAULT_LABELS } from "$lib/vm/fault-descriptions.ts";
  import type { ControlPanel } from "$lib/state/control-panel.svelte.ts";

  /**
   * The status requests of the node chosen above (docs/adrs/0016-status-request-with-route.md):
   * the automatic one, which brings the state of every other node of the network, its neighbors
   * included, and the directed ones, which measure the round trip to one node through the route of
   * its last reply.
   */
  let { panel }: { panel: ControlPanel } = $props();

  const requests = $derived(panel.statusRequests);
  const connection = $derived(requests.target);
  const obstacle = $derived(requests.obstacle);
  const pending = $derived(requests.pendingRequest);
  const targets = $derived(connection === null ? [] : listStatusRequestTargets(connection.state, panel.now));
  const lastRequestHostTime = $derived(requests.lastRequestHostTime);

  function describeLastDirected(target: StatusRequestTarget): string {
    const result = target.lastDirected;
    if (result === null) {
      return "—";
    }
    return result.outcome === "answered"
      ? formatMicrosecondsAsMilliseconds(result.roundTripMicroseconds)
      : "sin respuesta";
  }
</script>

<section class="panel-card flex flex-col gap-3" aria-labelledby="status-request-title" data-testid="status-requests">
  <h3 id="status-request-title" class="panel-section-title">
    {connection === null ? "Estado de la red" : "Estado de la red desde "}<span class="font-mono"
      >{connection?.state.identifier ?? ""}</span
    >
  </h3>

  <div class="flex flex-wrap items-center gap-x-4 gap-y-2">
    <label class="flex items-center gap-2 text-sm">
      <input type="checkbox" bind:checked={panel.statusRequests.automatic} />
      Pedir el estado de la red cada {STATUS_REQUEST_PERIOD_MILLISECONDS / 1000} s
    </label>
    <button
      type="button"
      class="panel-button"
      disabled={connection === null || obstacle !== null}
      title={obstacle === null ? undefined : STATUS_REQUEST_OBSTACLE_MESSAGES[obstacle]}
      onclick={() => requests.requestNow()}
    >
      Pedir ahora
    </button>
    <span class="text-xs text-muted tabular-nums">
      {#if connection === null}
        Falta elegir arriba un nodo conectado e identificado.
      {:else if lastRequestHostTime === null}
        Todavía sin pedidos a este nodo.
      {:else}
        Último pedido hace {formatDuration(panel.now - lastRequestHostTime)}.
      {/if}
    </span>
  </div>
  {#if connection !== null && obstacle !== null}
    <p class="text-sm text-warn">{STATUS_REQUEST_OBSTACLE_MESSAGES[obstacle]}</p>
  {/if}

  {#if connection !== null}
    {#if targets.length === 0}
      <p class="text-sm text-muted">Sin vecinos ni respuestas de estado todavía.</p>
    {:else}
      <div class="overflow-x-auto">
        <table class="panel-table">
          <thead>
            <tr>
              <th>Nodo</th>
              <th>Placa</th>
              <th>Versión activa</th>
              <th>Versión disponible</th>
              <th>VM</th>
              <th>Ruta</th>
              <th>Saltos</th>
              <th>Última respuesta</th>
              <th>Ida y vuelta</th>
              <th><span class="sr-only">Consultar</span></th>
            </tr>
          </thead>
          <tbody>
            {#each targets as target (target.id)}
              {@const waiting = pending?.node === target.id}
              <tr>
                <td class="font-mono font-semibold">{target.id}</td>
                <td>{target.model ?? "—"}</td>
                <td class="font-mono">{formatImageVersion(target.activeVersion)}</td>
                <td class="font-mono">{formatImageVersion(target.availableVersion)}</td>
                <td
                  class="min-w-36 text-xs {target.virtualMachine !== null && hasVirtualMachineTrouble(target.virtualMachine)
                    ? 'text-danger'
                    : ''}"
                >
                  {#if target.virtualMachine === null}
                    sin datos
                  {:else}
                    {target.virtualMachine.vmFault === null ? "sin fallas" : VM_FAULT_LABELS[target.virtualMachine.vmFault]}
                    {#if target.virtualMachine.vmFailing}· falló desde su último HELLO{/if}
                  {/if}
                </td>
                <td class="font-mono text-xs">{describeRelays(target.route)}</td>
                <td class="tabular-nums">{target.hops}</td>
                <td class="whitespace-nowrap tabular-nums">
                  {target.lastReplyHostTime === null
                    ? "—"
                    : `hace ${formatDuration(panel.now - target.lastReplyHostTime)}`}
                </td>
                <td
                  class="whitespace-nowrap tabular-nums {target.lastDirected?.outcome === 'lost' ? 'text-warn' : ''}"
                  title={target.lastDirected === null
                    ? undefined
                    : `Consulta de hace ${formatDuration(panel.now - target.lastDirected.hostTime)}, con ${target.lastDirected.hops} ${target.lastDirected.hops === 1 ? "salto" : "saltos"}`}
                >
                  {waiting ? "esperando…" : describeLastDirected(target)}
                </td>
                <td>
                  <button
                    type="button"
                    class="panel-button px-2 py-0.5"
                    aria-label="Consultar el estado de {target.id}"
                    title={obstacle !== null
                      ? STATUS_REQUEST_OBSTACLE_MESSAGES[obstacle]
                      : pending !== null
                        ? `El nodo espera la respuesta de ${pending.node}.`
                        : `Pedir el estado de ${target.id} por esta ruta y medir la ida y vuelta`}
                    disabled={obstacle !== null || pending !== null}
                    onclick={() => requests.requestNode(target.id, target.route)}
                  >
                    Consultar
                  </button>
                </td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {/if}
    <p class="panel-hint">
      El pedido a toda la red lo responde cada nodo por la ruta que recorrió el pedido; los vecinos de
      {connection.state.identifier} responden sin intermediarios. La respuesta trae la placa, la VM, los paquetes
      transmitidos y los vecinos de cada nodo, que el HELLO no lleva. «Consultar» pide el estado de un solo nodo por
      esa ruta y mide el tiempo de ida y vuelta. Un nodo sin placa ni versiones y sin última respuesta es uno que
      otro nodo lista como vecino pero cuya respuesta no llegó: «Consultar» se la pide a través de ese nodo. Un nodo sin respuestas durante {REMOTE_NODE_EXPIRY_MILLISECONDS / 1000} s
      sale del grafo.
    </p>
  {/if}
</section>
