/**
 * When the panel asks the network for its state (docs/adrs/0016-status-request-with-route.md): the period of the automatic
 * status request, how long the panel keeps a node it only knows by status replies, and the rule
 * that tells whether a request is due and whether the node may take one now. The timer that
 * applies it is in the state layer (state/status-requests.svelte.ts).
 */
import { isRunActive, type TestRunProgressState } from "$lib/measurements/test-run-progress.ts";
import type { ConnectivityState } from "./connectivity-state.ts";

/** Time between two automatic status requests to the node chosen in the panel. */
export const STATUS_REQUEST_PERIOD_MILLISECONDS = 30_000;

/** Automatic requests that a remote node may leave unanswered before the panel forgets it. */
export const REMOTE_NODE_EXPIRY_PERIODS = 3;

/** What the replies of the last of those requests may take to arrive. */
export const REMOTE_NODE_EXPIRY_MARGIN_MILLISECONDS = 10_000;

/** A remote node leaves the panel after this long without a status reply. */
export const REMOTE_NODE_EXPIRY_MILLISECONDS =
  REMOTE_NODE_EXPIRY_PERIODS * STATUS_REQUEST_PERIOD_MILLISECONDS +
  REMOTE_NODE_EXPIRY_MARGIN_MILLISECONDS;

/**
 * What keeps the panel from sending a status request to a node: a radio test of the panel, whose
 * packets the request and its replies would disturb; a run of the node, which answers `busy`; its
 * HELLO messages held, which make it answer `busy` and neither relay nor answer; or a node that
 * has not told yet whether it holds them.
 */
export type StatusRequestObstacle = "test" | "run" | "presence" | "unreported";

export const STATUS_REQUEST_OBSTACLE_MESSAGES: {
  readonly [Obstacle in StatusRequestObstacle]: string;
} = {
  test: "Hay una prueba de radio en curso: el pedido de estado espera a que termine.",
  run: "El nodo tiene una corrida en curso: el pedido de estado espera a que termine.",
  presence: "El nodo tiene los HELLO suspendidos: el pedido de estado espera a que los reanude.",
  unreported: "El nodo todavía no informó si emite sus HELLO: falta consultar su estado.",
};

export function findStatusRequestObstacle(
  state: ConnectivityState & TestRunProgressState,
  hasActiveTest: boolean,
): StatusRequestObstacle | null {
  if (hasActiveTest) {
    return "test";
  }
  if (isRunActive(state)) {
    return "run";
  }
  if (state.presence === null) {
    return "unreported";
  }
  return state.presence.state === "off" ? "presence" : null;
}

/**
 * True when the node has not been asked yet, or was asked a period ago or longer, at host time
 * `now`.
 */
export function isStatusRequestDue(lastRequestHostTime: number | null, now: number): boolean {
  return (
    lastRequestHostTime === null || now - lastRequestHostTime >= STATUS_REQUEST_PERIOD_MILLISECONDS
  );
}
