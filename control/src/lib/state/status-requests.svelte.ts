/**
 * The status requests of the panel (docs/adrs/0016-status-request-with-route.md): the automatic one, which asks the node chosen
 * above for the state of the network every STATUS_REQUEST_PERIOD_MILLISECONDS, and the directed
 * ones, which ask one node through a known route and measure the round trip. The rule of when a
 * request is due and what holds it back is in nodes/status-request-schedule.ts; the panel calls
 * `poll` on every tick of its clock.
 */
import {
  STATUS_REQUEST_COMMAND,
  buildStatusRequestCommand,
} from "$lib/commands/console-command.ts";
import type { ConsoleEvent, NodeIdentifier } from "$lib/console/console-event.ts";
import type { IdentifiedConnection } from "$lib/node-session/connection-view.ts";
import {
  findStatusRequestObstacle,
  isStatusRequestDue,
  type StatusRequestObstacle,
} from "$lib/nodes/status-request-schedule.ts";
import type { TimeSource } from "$lib/utils/time-source.ts";

/** What the status requests read from the panel. */
export interface StatusRequestPanel {
  readonly nodes: {
    /** The node chosen above, when it takes commands. */
    readonly selectedIdentified: IdentifiedConnection | null;
  };
  /** True while any radio test of the panel runs. */
  readonly hasActiveTest: boolean;
}

export interface StatusRequestOptions {
  readonly timeSource: TimeSource;
  /** Sends a command line to the connection of `key`; false when it did not leave. */
  readonly send: (key: string, line: string) => Promise<boolean>;
}

/** A directed request that a connection sent and whose reply, or loss, has not arrived. */
export interface PendingStatusRequest {
  readonly node: NodeIdentifier;
  readonly hostTime: number;
}

export class StatusRequests {
  /** Whether the panel asks the node chosen above for the state of the network every period. */
  automatic = $state(true);
  /** The directed request each connection waits for, by connection key. */
  pending = $state.raw<ReadonlyMap<string, PendingStatusRequest>>(new Map());
  /** Host time of the last broadcast request the panel sent to each node. */
  lastRequestHostTimes = $state.raw<ReadonlyMap<NodeIdentifier, number>>(new Map());

  readonly #panel: StatusRequestPanel;
  readonly #timeSource: TimeSource;
  readonly #send: StatusRequestOptions["send"];

  constructor(panel: StatusRequestPanel, options: StatusRequestOptions) {
    this.#panel = panel;
    this.#timeSource = options.timeSource;
    this.#send = options.send;
  }

  /** The node every request goes to: the node chosen above, when it takes commands. */
  get target(): IdentifiedConnection | null {
    return this.#panel.nodes.selectedIdentified;
  }

  /** Why the node chosen takes no status request now; null when it does, or when there is none. */
  get obstacle(): StatusRequestObstacle | null {
    const target = this.target;
    return target === null
      ? null
      : findStatusRequestObstacle(target.state, this.#panel.hasActiveTest);
  }

  /** Host time of the last broadcast request to the node chosen; null when it was never asked. */
  get lastRequestHostTime(): number | null {
    const target = this.target;
    return target === null
      ? null
      : (this.lastRequestHostTimes.get(target.state.identifier) ?? null);
  }

  /** The directed request the node chosen waits for, or null. */
  get pendingRequest(): PendingStatusRequest | null {
    const target = this.target;
    return target === null ? null : (this.pending.get(target.key) ?? null);
  }

  /** Sends the automatic request to the node chosen when it is enabled, due and not held back. */
  poll(): void {
    const target = this.target;
    if (
      !this.automatic ||
      target === null ||
      this.obstacle !== null ||
      !isStatusRequestDue(this.lastRequestHostTime, this.#timeSource.now())
    ) {
      return;
    }
    void this.#broadcast(target);
  }

  /** Asks the network for its state now, whatever the period; false when nothing was sent. */
  async requestNow(): Promise<boolean> {
    const target = this.target;
    return target !== null && this.obstacle === null && (await this.#broadcast(target));
  }

  /**
   * Asks `node` for its state through `route`, in order from the node chosen; false when nothing
   * was sent. The node chosen takes one directed request at a time.
   */
  async requestNode(node: NodeIdentifier, route: readonly NodeIdentifier[]): Promise<boolean> {
    const target = this.target;
    const result = buildStatusRequestCommand(node, route);
    if (
      target === null ||
      this.obstacle !== null ||
      this.pending.has(target.key) ||
      !result.valid
    ) {
      return false;
    }
    this.#setPending(target.key, { node, hostTime: this.#timeSource.now() });
    if (!(await this.#send(target.key, result.command))) {
      this.#setPending(target.key, null);
      return false;
    }
    return true;
  }

  /**
   * Hears an event of the connection of `key`: the reply to its directed request, its loss, the
   * error that refused it or the boot of its node end the wait.
   */
  acceptEvent(key: string, event: ConsoleEvent): void {
    const pending = this.pending.get(key);
    if (pending === undefined) {
      return;
    }
    const ended =
      (event.ev === "status_reply" && event.rtt !== null && event.src === pending.node) ||
      (event.ev === "status_lost" && event.dst === pending.node) ||
      (event.ev === "error" && event.cmd === STATUS_REQUEST_COMMAND) ||
      event.ev === "boot";
    if (ended) {
      this.#setPending(key, null);
    }
  }

  /** Forgets the directed request of a connection that closed. */
  forgetConnection(key: string): void {
    this.#setPending(key, null);
  }

  async #broadcast(target: IdentifiedConnection): Promise<boolean> {
    // Recorded before the answer, so that a command that fails is not sent again every second.
    const times = new Map(this.lastRequestHostTimes);
    times.set(target.state.identifier, this.#timeSource.now());
    this.lastRequestHostTimes = times;
    return this.#send(target.key, STATUS_REQUEST_COMMAND);
  }

  #setPending(key: string, request: PendingStatusRequest | null): void {
    if (request === null && !this.pending.has(key)) {
      return;
    }
    const pending = new Map(this.pending);
    if (request === null) {
      pending.delete(key);
    } else {
      pending.set(key, request);
    }
    this.pending = pending;
  }
}
