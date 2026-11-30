/**
 * The nodes that a node knows by status replies (`status_reply`;
 * docs/adrs/0016-status-request-with-route.md): those that answered a status request of the node,
 * its neighbors included, with the route each reply came back through, and the result of the last
 * directed request to each node. A reply is the only source of the model, the state of the VM, the
 * transmitted packets and the neighbors of another node: a HELLO carries only its versions. A reply
 * tells no link quality with the node that asked, and the firmware keeps no table of these nodes:
 * only the panel does.
 */
import type {
  BoardModel,
  ConsoleEvent,
  ReportedNeighbor,
  NodeIdentifier,
} from "$lib/console/console-event.ts";
import type { VmFault } from "$lib/vm/virtual-machine.ts";
import { REMOTE_NODE_EXPIRY_MILLISECONDS } from "./status-request-schedule.ts";

export interface RemoteNodeRecord {
  readonly id: NodeIdentifier;
  /** Null when the reply carries a model code outside the contract. */
  readonly model: BoardModel | null;
  /** Active version of the remote node. */
  readonly version: number;
  /** Available version of the remote node. */
  readonly availableVersion: number;
  /** Last VM fault of the remote node since its activation; null when there was none. */
  readonly vmFault: VmFault | null;
  /** True when the program of the remote node faulted since its last HELLO. */
  readonly vmFailing: boolean;
  /** Packets the remote node reported as transmitted in its last reply. */
  readonly transmitted: number;
  /**
   * The nodes between the node that asked and the remote node, in order from the first; empty for
   * a neighbor.
   */
  readonly route: readonly NodeIdentifier[];
  /** Number of the request that the last reply answered. */
  readonly requestNumber: number;
  /** Host time of the last status reply of the remote node. */
  readonly lastHeardHostTime: number;
  /** How the remote node hears its own neighbors, from its last reply. */
  readonly reportedNeighbors: readonly ReportedNeighbor[];
}

/** How the last directed status request to a node ended. */
export type DirectedStatusResult =
  | {
      readonly outcome: "answered";
      readonly node: NodeIdentifier;
      readonly hostTime: number;
      /** Transmissions from the node that asked to `node`: the nodes of the route plus one. */
      readonly hops: number;
      readonly roundTripMicroseconds: number;
    }
  | {
      readonly outcome: "lost";
      readonly node: NodeIdentifier;
      readonly hostTime: number;
      readonly hops: number;
      readonly timeoutMilliseconds: number;
    };

export interface RemoteNodeTableState {
  /** Sorted by identifier. */
  readonly remoteNodes: readonly RemoteNodeRecord[];
  /** The last result per node, sorted by identifier. */
  readonly directedStatusResults: readonly DirectedStatusResult[];
}

export const INITIAL_REMOTE_NODE_TABLE_STATE: RemoteNodeTableState = {
  remoteNodes: [],
  directedStatusResults: [],
};

/** Transmissions that a packet takes through `route` to the node after it. */
export function hopCountOf(route: readonly NodeIdentifier[]): number {
  return route.length + 1;
}

function withResult(
  results: readonly DirectedStatusResult[],
  result: DirectedStatusResult,
): DirectedStatusResult[] {
  return [...results.filter((other) => other.node !== result.node), result].sort((first, second) =>
    first.node.localeCompare(second.node),
  );
}

export function reduceRemoteNodeTable<State extends RemoteNodeTableState>(
  state: State,
  event: ConsoleEvent,
  hostTime: number,
): State {
  switch (event.ev) {
    case "boot":
      // The outstanding request of the node is gone with its boot; the results are history.
      return { ...state, remoteNodes: [] };
    case "status_reply": {
      const record: RemoteNodeRecord = {
        id: event.src,
        model: event.model,
        version: event.version,
        availableVersion: event.available,
        vmFault: event.vm_fault,
        vmFailing: event.vm_failing,
        transmitted: event.tx,
        route: event.route,
        requestNumber: event.n,
        lastHeardHostTime: hostTime,
        reportedNeighbors: event.neighbors,
      };
      return {
        ...state,
        remoteNodes: [...state.remoteNodes.filter((node) => node.id !== event.src), record].sort(
          (first, second) => first.id.localeCompare(second.id),
        ),
        directedStatusResults:
          event.rtt === null
            ? state.directedStatusResults
            : withResult(state.directedStatusResults, {
                outcome: "answered",
                node: event.src,
                hostTime,
                hops: hopCountOf(event.route),
                roundTripMicroseconds: event.rtt,
              }),
      };
    }
    case "status_lost":
      return {
        ...state,
        directedStatusResults: withResult(state.directedStatusResults, {
          outcome: "lost",
          node: event.dst,
          hostTime,
          hops: event.hops,
          timeoutMilliseconds: event.timeout,
        }),
      };
    default:
      return state;
  }
}

/** Milliseconds since the last status reply of the remote node, at host time `now`. */
export function remoteNodeAge(node: RemoteNodeRecord, now: number): number {
  return Math.max(0, now - node.lastHeardHostTime);
}

/**
 * True when no status reply of the remote node arrived for REMOTE_NODE_EXPIRY_MILLISECONDS, at
 * host time `now`.
 */
export function isRemoteNodeExpired(node: RemoteNodeRecord, now: number): boolean {
  return remoteNodeAge(node, now) > REMOTE_NODE_EXPIRY_MILLISECONDS;
}

/**
 * What the last status reply of the node `id` told the node of `state`, or null when it never
 * answered or its reply expired at host time `now`.
 */
export function findStatusReply(
  state: RemoteNodeTableState,
  id: NodeIdentifier,
  now: number,
): RemoteNodeRecord | null {
  const record = state.remoteNodes.find((node) => node.id === id);
  return record === undefined || isRemoteNodeExpired(record, now) ? null : record;
}
