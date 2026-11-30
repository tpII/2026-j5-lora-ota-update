/**
 * The neighbors of a node, from the HELLO messages it hears (`hello`) and the entries of its
 * neighbor table that `status` lists (`neighbor`). A HELLO carries only the versions of its sender:
 * the model, the state of the VM and the neighbors of a neighbor come with its status reply
 * (remote-node-table.ts).
 */
import type {
  ConsoleEvent,
  HelloEvent,
  NeighborEvent,
  NodeIdentifier,
} from "$lib/console/console-event.ts";
import { isNeighborExpired as isNeighborExpiredAfter } from "$lib/protocol/protocol-contract.ts";

export interface NeighborRecord {
  readonly id: NodeIdentifier;
  /**
   * Active version of the neighbor, the program its VM runs; null while the node heard it only by
   * frames other than a HELLO.
   */
  readonly version: number | null;
  /** Available version of the neighbor, the highest whose verified image it holds; null as `version`. */
  readonly availableVersion: number | null;
  readonly rssi: number;
  readonly snr: number;
  /** Frequency error of the last HELLO, in Hz; null when only a `neighbor` event was seen. */
  readonly frequencyError: number | null;
  /** Host time of the last packet received from the neighbor. */
  readonly lastHeardHostTime: number;
  readonly helloCount: number;
}

export interface NeighborTableState {
  /** Sorted by identifier. */
  readonly neighbors: readonly NeighborRecord[];
}

export const INITIAL_NEIGHBOR_TABLE_STATE: NeighborTableState = { neighbors: [] };

/**
 * Host time of the last packet the observer heard from the neighbor an event describes, for an
 * event received at `hostTime`: a HELLO is heard now, a `neighbor` entry `age` milliseconds ago.
 */
export function neighborLastHeardHostTime(
  event: HelloEvent | NeighborEvent,
  hostTime: number,
): number {
  return event.ev === "hello" ? hostTime : hostTime - event.age;
}

function neighborRecordOf(
  event: HelloEvent | NeighborEvent,
  hostTime: number,
  previous: NeighborRecord | undefined,
): NeighborRecord {
  const announced = {
    version: event.version,
    availableVersion: event.available,
    rssi: event.rssi,
    snr: event.snr,
    lastHeardHostTime: neighborLastHeardHostTime(event, hostTime),
  };
  return event.ev === "hello"
    ? {
        id: event.src,
        ...announced,
        frequencyError: event.ferr,
        helloCount: (previous?.helloCount ?? 0) + 1,
      }
    : {
        id: event.id,
        ...announced,
        frequencyError: previous?.frequencyError ?? null,
        helloCount: previous?.helloCount ?? 0,
      };
}

export function reduceNeighborTable<State extends NeighborTableState>(
  state: State,
  event: ConsoleEvent,
  hostTime: number,
): State {
  switch (event.ev) {
    case "boot":
      // The node forgets its neighbors when it reboots.
      return { ...state, neighbors: [] };
    case "hello":
    case "neighbor": {
      const identifier = event.ev === "hello" ? event.src : event.id;
      const previous = state.neighbors.find((neighbor) => neighbor.id === identifier);
      const others = state.neighbors.filter((neighbor) => neighbor.id !== identifier);
      return {
        ...state,
        neighbors: [...others, neighborRecordOf(event, hostTime, previous)].sort((first, second) =>
          first.id.localeCompare(second.id),
        ),
      };
    }
    default:
      return state;
  }
}

/** Milliseconds since the last packet of the neighbor, at host time `now`. */
export function neighborAge(neighbor: NeighborRecord, now: number): number {
  return Math.max(0, now - neighbor.lastHeardHostTime);
}

/** True when the node has dropped the neighbor from its table, at host time `now`. */
export function isNeighborExpired(neighbor: NeighborRecord, now: number): boolean {
  return isNeighborExpiredAfter(neighborAge(neighbor, now));
}
