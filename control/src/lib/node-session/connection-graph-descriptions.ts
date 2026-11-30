/**
 * How the panel writes, in Spanish, what the connection graph knows about a node and a link: the
 * graph tooltips and the tables of the update section use the same words.
 */
import { formatDuration, formatRssi, formatSnr } from "$lib/utils/format.ts";
import { VM_FAULT_LABELS } from "$lib/vm/fault-descriptions.ts";
import type { GraphNode, GraphRoute, LinkQuality } from "./connection-graph.ts";

/** The VM of a node: its last fault since the activation and whether it failed since its last HELLO. */
export function describeVirtualMachine(node: GraphNode): string {
  // A HELLO and the neighbor list of another node carry no VM state: only a status reply does.
  if (!node.vmStateKnown) {
    return "sin datos";
  }
  // Short enough for one line of the graph tooltip when the VM has not failed.
  const fault =
    node.vmFault === null ? "sin fallas" : `última falla: ${VM_FAULT_LABELS[node.vmFault]}`;
  return node.vmFailing === true ? `${fault}; falló desde su último HELLO` : fault;
}

/**
 * The nodes a status reply came back through, from the node that asked: "C3A1 → D6D8", or
 * "directa" for a neighbor.
 */
export function describeRelays(relays: readonly string[]): string {
  return relays.length === 0 ? "directa" : relays.join(" → ");
}

/** The route of a node known by a status reply: "desde D6D8 vía C3A1 → D6D8". */
export function describeRoute(route: GraphRoute): string {
  return route.relays.length === 0
    ? `directa desde ${route.from}`
    : `desde ${route.from} vía ${describeRelays(route.relays)}`;
}

/** How one end of a link hears the other: "-71,5 dBm · 6,25 dB". */
export function describeHearing(quality: LinkQuality | null): string {
  return quality === null ? "sin datos" : `${formatRssi(quality.rssi)} · ${formatSnr(quality.snr)}`;
}

/** Since when the panel knows nothing newer about a node, at host time `now`. */
export function describeLastHeard(node: GraphNode, now: number): string {
  if (node.connected) {
    return "consola abierta";
  }
  return node.lastHeardHostTime === null
    ? "—"
    : `hace ${formatDuration(now - node.lastHeardHostTime)}`;
}
