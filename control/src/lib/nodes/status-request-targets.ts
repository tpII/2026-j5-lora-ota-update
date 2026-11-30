/**
 * The nodes that a node can ask for their state with a directed status request, each with the
 * route the request takes: its neighbors, which it reaches directly whether they have answered a
 * request or not, and the nodes whose status replies told the route they came back through. The Red section lists them with the result of the
 * last directed request to each, which measures the round trip by number of hops (M4).
 */
import type { BoardModel, NodeIdentifier } from "$lib/console/console-event.ts";
import { isNeighborExpired, type NeighborTableState } from "./neighbor-table.ts";
import {
  hopCountOf,
  isRemoteNodeExpired,
  type DirectedStatusResult,
  type RemoteNodeTableState,
} from "./remote-node-table.ts";

export interface StatusRequestTarget {
  readonly id: NodeIdentifier;
  readonly model: BoardModel | null;
  /** The nodes between the node that asks and the target, in order; empty for a neighbor. */
  readonly route: readonly NodeIdentifier[];
  readonly hops: number;
  /** Host time of the last status reply of the target; null when it never answered. */
  readonly lastReplyHostTime: number | null;
  /** How the last directed request to the target ended; null before the first one. */
  readonly lastDirected: DirectedStatusResult | null;
}

/**
 * The targets of the node of `state` at host time `now`, sorted by number of hops and then by
 * identifier. A neighbor is reached directly even when an older reply of it came through another
 * node; expired neighbors and expired remote nodes are left out.
 */
export function listStatusRequestTargets(
  state: NeighborTableState & RemoteNodeTableState,
  now: number,
): StatusRequestTarget[] {
  const results = new Map(state.directedStatusResults.map((result) => [result.node, result]));
  const remoteNodes = new Map(state.remoteNodes.map((node) => [node.id, node]));
  const targets = new Map<NodeIdentifier, StatusRequestTarget>();
  for (const neighbor of state.neighbors) {
    if (isNeighborExpired(neighbor, now)) {
      continue;
    }
    targets.set(neighbor.id, {
      id: neighbor.id,
      // A HELLO does not tell the model of a neighbor: only its status reply does.
      model: remoteNodes.get(neighbor.id)?.model ?? null,
      route: [],
      hops: 1,
      lastReplyHostTime: remoteNodes.get(neighbor.id)?.lastHeardHostTime ?? null,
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
      route: remote.route,
      hops: hopCountOf(remote.route),
      lastReplyHostTime: remote.lastHeardHostTime,
      lastDirected: results.get(remote.id) ?? null,
    });
  }
  return [...targets.values()].sort(
    (first, second) => first.hops - second.hops || first.id.localeCompare(second.id),
  );
}
