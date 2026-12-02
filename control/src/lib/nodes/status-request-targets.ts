/**
 * The nodes that a node can ask for their state with a directed status request, each with the
 * route the request takes: its neighbors, which it reaches directly whether they have answered a
 * request or not, the nodes whose status replies told the route they came back through, and the
 * nodes that never answered but that one of those lists as a neighbor, through that node. The Red
 * section lists them with the result of the last directed request to each, which measures the
 * round trip by number of hops (M4).
 */
import type { BoardModel, NodeIdentifier } from "$lib/console/console-event.ts";
import type { VmFault } from "$lib/vm/virtual-machine.ts";
import { MAXIMUM_ROUTE_LENGTH } from "$lib/protocol/protocol-contract.ts";
import { isNeighborExpired, type NeighborTableState } from "./neighbor-table.ts";
import {
  hopCountOf,
  isRemoteNodeExpired,
  type DirectedStatusResult,
  type RemoteNodeRecord,
  type RemoteNodeTableState,
} from "./remote-node-table.ts";

/** The state of the VM of a node, as its last status reply told it. */
export interface ReportedVirtualMachineState {
  /** Last fault since the activation; null when there was none. */
  readonly vmFault: VmFault | null;
  /** True when the program faulted since the last HELLO of the node. */
  readonly vmFailing: boolean;
}

export interface StatusRequestTarget {
  readonly id: NodeIdentifier;
  /** Null until the target answers a request: a HELLO does not tell the model. */
  readonly model: BoardModel | null;
  /**
   * Active version of the target: of a neighbor, the one its last HELLO announced, which leaves as
   * soon as the version changes; otherwise that of its last status reply. Null when unknown.
   */
  readonly activeVersion: number | null;
  /** Available version of the target, from the same source as `activeVersion`. */
  readonly availableVersion: number | null;
  /** Null until the target answers a request: a HELLO does not tell the state of the VM. */
  readonly virtualMachine: ReportedVirtualMachineState | null;
  /** The nodes between the node that asks and the target, in order; empty for a neighbor. */
  readonly route: readonly NodeIdentifier[];
  readonly hops: number;
  /** Host time of the last status reply of the target; null when it never answered. */
  readonly lastReplyHostTime: number | null;
  /** How the last directed request to the target ended; null before the first one. */
  readonly lastDirected: DirectedStatusResult | null;
}

function virtualMachineOf(reply: RemoteNodeRecord | null): ReportedVirtualMachineState | null {
  return reply === null ? null : { vmFault: reply.vmFault, vmFailing: reply.vmFailing };
}

/**
 * The targets of the node of `state` at host time `now`, sorted by number of hops and then by
 * identifier. A neighbor is reached directly even when an older reply of it came through another
 * node; expired neighbors and expired remote nodes are left out. A node that only the neighbor
 * list of a reply names, because its own reply never arrived, is reached through the nearest node
 * that lists it.
 */
export function listStatusRequestTargets(
  state: NeighborTableState & RemoteNodeTableState & { readonly identifier: NodeIdentifier | null },
  now: number,
): StatusRequestTarget[] {
  const results = new Map(state.directedStatusResults.map((result) => [result.node, result]));
  const remoteNodes = new Map(state.remoteNodes.map((node) => [node.id, node]));
  const targets = new Map<NodeIdentifier, StatusRequestTarget>();
  for (const neighbor of state.neighbors) {
    if (isNeighborExpired(neighbor, now)) {
      continue;
    }
    const reply = remoteNodes.get(neighbor.id) ?? null;
    targets.set(neighbor.id, {
      id: neighbor.id,
      model: reply?.model ?? null,
      activeVersion: neighbor.version ?? reply?.version ?? null,
      availableVersion: neighbor.availableVersion ?? reply?.availableVersion ?? null,
      virtualMachine: virtualMachineOf(reply),
      route: [],
      hops: 1,
      lastReplyHostTime: reply?.lastHeardHostTime ?? null,
      lastDirected: results.get(neighbor.id) ?? null,
    });
  }
  for (const remote of state.remoteNodes) {
    if (targets.has(remote.id) || isRemoteNodeExpired(remote, now)) {
      continue;
    }
    targets.set(remote.id, {
      id: remote.id,
      model: remote.model,
      activeVersion: remote.version,
      availableVersion: remote.availableVersion,
      virtualMachine: virtualMachineOf(remote),
      route: remote.route,
      hops: hopCountOf(remote.route),
      lastReplyHostTime: remote.lastHeardHostTime,
      lastDirected: results.get(remote.id) ?? null,
    });
  }
  const byHops = (first: StatusRequestTarget, second: StatusRequestTarget): number =>
    first.hops - second.hops || first.id.localeCompare(second.id);
  for (const lister of [...targets.values()].sort(byHops)) {
    const reply = remoteNodes.get(lister.id);
    const route = [...lister.route, lister.id];
    if (
      reply === undefined ||
      isRemoteNodeExpired(reply, now) ||
      route.length > MAXIMUM_ROUTE_LENGTH
    ) {
      continue;
    }
    for (const heard of reply.reportedNeighbors) {
      // A route cannot pass through the node it leads to.
      if (heard.id === state.identifier || targets.has(heard.id) || route.includes(heard.id)) {
        continue;
      }
      targets.set(heard.id, {
        id: heard.id,
        model: null,
        activeVersion: null,
        availableVersion: null,
        virtualMachine: null,
        route,
        hops: hopCountOf(route),
        lastReplyHostTime: null,
        lastDirected: results.get(heard.id) ?? null,
      });
    }
  }
  return [...targets.values()].sort(byHops);
}
