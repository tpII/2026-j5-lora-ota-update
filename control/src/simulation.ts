/**
 * Entry of the simulation build of the panel (simulation.html, vite.simulation.config.ts), which
 * tools/capture_control_panel_screenshots.sh serves to take the screenshots of the reports. It
 * replaces Web Serial and WebSocket with two simulated nodes on the system clock and then starts
 * the panel as src/main.ts does. The production build never includes this file.
 *
 * The network: D6D8, a V4.3 behind the serial port, and F604, a V2 behind the WebSocket, hear each
 * other. D6D8 also hears 9C41 and B013, two nodes the panel does not reach, and 9C41 hears E720,
 * which D6D8 does not hear: the panel learns of E720 from the neighbor list of 9C41 and from the
 * status replies that 9C41 relays. The three nodes the panel does not reach are scripted: they
 * send their HELLO to D6D8 and answer the status requests that D6D8 puts on the air.
 */
import type { BoardModel, NodeIdentifier } from "$lib/console/console-event.ts";
import {
  BROADCAST_IDENTIFIER,
  DEFAULT_RADIO_SETTINGS,
  FIRST_HELLO_MAXIMUM_DELAY_MILLISECONDS,
  HELLO_JITTER_MILLISECONDS,
  HELLO_PERIOD_MILLISECONDS,
} from "$lib/protocol/protocol-contract.ts";
import { installSimulatedConsoleAccess } from "$lib/testing/simulated-console-access.ts";
import {
  SimulatedNetwork,
  SimulatedNode,
  type SimulatedNodeState,
  type StateNeighborEntry,
  type LinkQuality,
  type SimulatedFrame,
  type SimulatedFrameBody,
} from "$lib/testing/simulated-node.ts";
import { SYSTEM_TIME_SOURCE } from "$lib/utils/time-source.ts";

/** The nodes booted this long before the page opened. */
const UPTIME_AT_START_MILLISECONDS = 180_000;

/** Spread of the link quality around its level, as two boards on a table show it. */
const RSSI_SPREAD_DB = 3;
const SNR_SPREAD_DB = 1;
const FREQUENCY_ERROR_RANGE_HZ = { minimum: -190, maximum: -130 } as const;

/** Every how many echo requests F604 does not hear one. */
const ECHO_LOSS_PERIOD = 23;

/** Packets of a run that F604 does not hear. */
const LOST_TEST_PACKETS: readonly number[] = [137, 251];

/** RSSI and SNR at which a node hears each other node. */
type HearingLevels = Readonly<
  Record<NodeIdentifier, { readonly rssi: number; readonly snr: number }>
>;

function spread(level: number, width: number): number {
  return Math.round((level + (Math.random() - 0.5) * width) * 100) / 100;
}

function hearingOf(levels: HearingLevels): (frame: SimulatedFrame) => LinkQuality {
  return (frame) => {
    const level = levels[frame.source] ?? { rssi: -100, snr: -5 };
    return {
      rssi: spread(level.rssi, RSSI_SPREAD_DB),
      snr: spread(level.snr, SNR_SPREAD_DB),
      frequencyError:
        FREQUENCY_ERROR_RANGE_HZ.minimum +
        Math.random() * (FREQUENCY_ERROR_RANGE_HZ.maximum - FREQUENCY_ERROR_RANGE_HZ.minimum),
    };
  };
}

/**
 * A node the panel does not reach. D6D8 hears its HELLO messages directly, which tell only its
 * versions, or only knows it through `relay`, the scripted node that relays its status replies.
 */
interface RemoteNode {
  readonly id: NodeIdentifier;
  readonly relay: NodeIdentifier | null;
  readonly model: BoardModel;
  readonly epoch: number;
  readonly state: Omit<SimulatedNodeState, "model" | "transmitted">;
  readonly neighbors: readonly StateNeighborEntry[];
}

const REMOTE_NODES: readonly RemoteNode[] = [
  {
    id: "9C41",
    relay: null,
    model: "V2",
    epoch: 3,
    state: { version: 1762300800, available: 1762390000, vmFault: null, vmFailing: false },
    neighbors: [
      { id: "D6D8", rssi: -95, snr: -3.5 },
      { id: "E720", rssi: -88, snr: 1.25 },
    ],
  },
  {
    id: "B013",
    relay: null,
    model: "V4.3",
    epoch: 3,
    state: {
      version: 1762300800,
      available: 1762300800,
      vmFault: "division_by_zero",
      vmFailing: true,
    },
    neighbors: [{ id: "D6D8", rssi: -81, snr: 3 }],
  },
  {
    id: "E720",
    relay: "9C41",
    model: "V2",
    epoch: 5,
    state: { version: 1762300800, available: 1762300800, vmFault: null, vmFailing: false },
    neighbors: [{ id: "9C41", rssi: -87, snr: 1.5 }],
  },
];

/** Packets the remote nodes had sent when the page opened. */
const REMOTE_TRANSMITTED_AT_START = 40;

/** How long each remote node waits, one after the other, to answer a broadcast status request. */
const STATUS_REPLY_DELAY_MILLISECONDS = 400;
/** How long a directed status request takes to come back answered from a remote node. */
const DIRECTED_REPLY_DELAY_MILLISECONDS = 120;

const bootHostTime = SYSTEM_TIME_SOURCE.now() - UPTIME_AT_START_MILLISECONDS;
const network = new SimulatedNetwork(SYSTEM_TIME_SOURCE);
const serialNode = new SimulatedNode(
  "D6D8",
  "V4.3",
  SYSTEM_TIME_SOURCE,
  {
    epoch: 7,
    bootHostTime,
    freeHeap: 248_312,
    wireless: { enabled: true, clients: 0 },
    hearing: hearingOf({
      F604: { rssi: -61, snr: 9.5 },
      "9C41": { rssi: -97, snr: -4.25 },
      B013: { rssi: -79, snr: 3.5 },
    }),
  },
  network,
);
const websocketNode = new SimulatedNode(
  "F604",
  "V2",
  SYSTEM_TIME_SOURCE,
  {
    epoch: 12,
    bootHostTime,
    freeHeap: 201_456,
    wireless: { enabled: true, clients: 1 },
    hearing: hearingOf({ D6D8: { rssi: -64, snr: 8.75 } }),
    losesEchoRequest: (number) => number % ECHO_LOSS_PERIOD === 0,
    losesPacket: (_run, index) => LOST_TEST_PACKETS.includes(index),
  },
  network,
);
serialNode.start();
websocketNode.start();

/** Packets each remote node has sent, HELLO messages and status frames alike. */
const remoteTransmitted = new Map<NodeIdentifier, number>(
  REMOTE_NODES.map((remote) => [remote.id, REMOTE_TRANSMITTED_AT_START]),
);

function countRemoteTransmission(id: NodeIdentifier): number {
  const count = (remoteTransmitted.get(id) ?? 0) + 1;
  remoteTransmitted.set(id, count);
  return count;
}

function remoteStateOf(remote: RemoteNode): {
  readonly state: SimulatedNodeState;
  readonly neighbors: readonly StateNeighborEntry[];
} {
  return {
    state: {
      ...remote.state,
      model: remote.model,
      transmitted: remoteTransmitted.get(remote.id) ?? 0,
    },
    neighbors: remote.neighbors,
  };
}

/** The frames of the remote nodes that D6D8 hears, numbered per source as its sequence. */
const remoteSequences = new Map<NodeIdentifier, number>();

function deliverToSerialNode(
  source: RemoteNode,
  destination: NodeIdentifier,
  body: SimulatedFrameBody,
): void {
  const sequence = (remoteSequences.get(source.id) ?? 0) + 1;
  remoteSequences.set(source.id, sequence);
  countRemoteTransmission(source.id);
  serialNode.receiveFrame({
    source: source.id,
    epoch: source.epoch,
    sequence,
    destination,
    channel: DEFAULT_RADIO_SETTINGS,
    body,
  });
}

REMOTE_NODES.filter((remote) => remote.relay === null).forEach((remote, position) => {
  const announce = (): void => {
    deliverToSerialNode(remote, BROADCAST_IDENTIFIER, {
      type: "hello",
      version: remote.state.version,
      available: remote.state.available,
    });
    SYSTEM_TIME_SOURCE.schedule(
      announce,
      HELLO_PERIOD_MILLISECONDS + (2 * Math.random() - 1) * HELLO_JITTER_MILLISECONDS,
    );
  };
  SYSTEM_TIME_SOURCE.schedule(announce, FIRST_HELLO_MAXIMUM_DELAY_MILLISECONDS * (position + 1));
});

/**
 * The remote nodes answer the status requests that D6D8 puts on the air
 * (docs/adrs/0016-status-request-with-route.md). Every one of them answers a broadcast request,
 * one that D6D8 sends itself or one that it relays for F604: the nodes that hear D6D8 with the
 * route the request brought, and E720 with 9C41 added to it. A directed request is answered by its
 * node, at the end of its route.
 */
network.observer = (sender, frame) => {
  const request = frame.body;
  if (sender !== serialNode || request.type !== "status_request") {
    return;
  }
  const broadcast = frame.destination === BROADCAST_IDENTIFIER;
  REMOTE_NODES.forEach((remote, position) => {
    const relay = REMOTE_NODES.find((other) => other.id === remote.relay) ?? null;
    // The node of the remote network that D6D8 hears on the way to `remote`.
    const neighbor = relay ?? remote;
    const route = broadcast
      ? relay === null
        ? request.route
        : [...request.route, relay.id]
      : request.route;
    const asked =
      broadcast ||
      (request.node === remote.id &&
        frame.destination === neighbor.id &&
        (relay === null || request.route.at(-1) === relay.id));
    if (!asked) {
      return;
    }
    SYSTEM_TIME_SOURCE.schedule(
      () => {
        if (relay !== null) {
          // The request that the relay passed on and the reply of the node behind it.
          countRemoteTransmission(relay.id);
          countRemoteTransmission(remote.id);
        }
        deliverToSerialNode(neighbor, serialNode.identifier, {
          type: "status_reply",
          number: request.number,
          requester: request.requester,
          node: remote.id,
          route,
          ...remoteStateOf(remote),
        });
      },
      broadcast
        ? STATUS_REPLY_DELAY_MILLISECONDS * (position + 1)
        : DIRECTED_REPLY_DELAY_MILLISECONDS,
    );
  });
};

installSimulatedConsoleAccess(serialNode, websocketNode);

await import("./main.ts");
