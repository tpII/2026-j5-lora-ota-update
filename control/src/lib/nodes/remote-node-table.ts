/**
 * The farther nodes of a node: those whose HELLO it receives only through another node, as a
 * RELAYED_HELLO (`relayed_hello`; docs/adrs/0014-hello-relay-in-the-mesh.md). Unlike a neighbor, a
 * remote node has no link quality with the node that heard the copy, and the firmware keeps no
 * table of them: only the panel does.
 */
import type {
  BoardModel,
  ConsoleEvent,
  HelloNeighborReport,
  NodeIdentifier,
} from "$lib/console/console-event.ts";
import { isNeighborExpired } from "$lib/protocol/protocol-contract.ts";
import type { VmFault } from "$lib/vm/virtual-machine.ts";

export interface RemoteNodeRecord {
  readonly id: NodeIdentifier;
  /** Null when the HELLO carries a model code outside the contract. */
  readonly model: BoardModel | null;
  /** Active version of the remote node. */
  readonly version: number;
  /** Available version of the remote node. */
  readonly availableVersion: number;
  /** Last VM fault of the remote node since its activation; null when there was none. */
  readonly vmFault: VmFault | null;
  /** True when the last tick of the remote node ended in a fault. */
  readonly vmFailing: boolean;
  /** Host time of the last RELAYED_HELLO of the remote node. */
  readonly lastHeardHostTime: number;
  /** How the remote node hears its own neighbors, from its last HELLO. */
  readonly reportedNeighbors: readonly HelloNeighborReport[];
}

export interface RemoteNodeTableState {
  /** Sorted by identifier. */
  readonly remoteNodes: readonly RemoteNodeRecord[];
}

export const INITIAL_REMOTE_NODE_TABLE_STATE: RemoteNodeTableState = { remoteNodes: [] };

export function reduceRemoteNodeTable<State extends RemoteNodeTableState>(
  state: State,
  event: ConsoleEvent,
  hostTime: number,
): State {
  switch (event.ev) {
    case "boot":
      return { ...state, remoteNodes: [] };
    case "relayed_hello": {
      const record: RemoteNodeRecord = {
        id: event.src,
        model: event.model,
        version: event.version,
        availableVersion: event.available,
        vmFault: event.vm_fault,
        vmFailing: event.vm_failing,
        lastHeardHostTime: hostTime,
        reportedNeighbors: event.neighbors,
      };
      return {
        ...state,
        remoteNodes: [...state.remoteNodes.filter((node) => node.id !== event.src), record].sort(
          (first, second) => first.id.localeCompare(second.id),
        ),
      };
    }
    default:
      return state;
  }
}

/**
 * True when no RELAYED_HELLO of the remote node arrived for as long as a neighbor takes to leave
 * the table, at host time `now`.
 */
export function isRemoteNodeExpired(node: RemoteNodeRecord, now: number): boolean {
  return isNeighborExpired(Math.max(0, now - node.lastHeardHostTime));
}
