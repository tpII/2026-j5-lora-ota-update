/**
 * Connection graph (es: grafo de conexiones): the nodes of the network and the links between
 * neighbors, with how each end hears the other, as the panel assembles them from the HELLO,
 * `neighbor` and `status_reply` events of every connected node. A HELLO tells the versions of a
 * neighbor and how the connected node hears it; a status reply tells the rest of the state of a
 * node and how it hears its own neighbors. Only the panel holds the graph; each node knows only its
 * own neighbors. The update feature reads the versions it announces (update/activation.ts).
 */
import type { BoardModel, NodeIdentifier } from "$lib/console/console-event.ts";
import type { VmFault } from "$lib/vm/virtual-machine.ts";
import { isNeighborExpired, type NeighborRecord } from "$lib/nodes/neighbor-table.ts";
import { isRemoteNodeExpired, type RemoteNodeRecord } from "$lib/nodes/remote-node-table.ts";
import type { NodeState } from "./node-state.ts";

/**
 * Where the panel learned the versions of a node: its own console, a HELLO or `neighbor` event
 * heard by a connected node, a status reply to a request of a connected node, or only the neighbor
 * list of another node, which carries no versions.
 */
export type GraphNodeSource = "console" | "neighbor" | "status" | "neighbor_list";

export const GRAPH_NODE_SOURCE_LABELS: { readonly [Source in GraphNodeSource]: string } = {
  console: "consola",
  neighbor: "HELLO de un vecino",
  status: "respuesta de estado",
  neighbor_list: "lista de vecinos de otro nodo",
};

/** The way a status reply came back to a connected node. */
export interface GraphRoute {
  /** The connected node that asked. */
  readonly from: NodeIdentifier;
  /** The nodes between `from` and the node that answered, in order from `from`. */
  readonly relays: readonly NodeIdentifier[];
}

export interface GraphNode {
  readonly id: NodeIdentifier;
  readonly model: BoardModel | null;
  /** True when the panel has a console open with the node. */
  readonly connected: boolean;
  readonly source: GraphNodeSource;
  /** Null when unknown. */
  readonly activeVersion: number | null;
  /** Null when unknown. */
  readonly availableVersion: number | null;
  /**
   * True when the panel knows the state of the VM of the node: from its console or from a status
   * reply. A HELLO does not carry it.
   */
  readonly vmStateKnown: boolean;
  /** Last VM fault since the activation; null when there was none or it is unknown. */
  readonly vmFault: VmFault | null;
  /** Null when unknown. */
  readonly vmFailing: boolean | null;
  /** Host time of the freshest information about the node; null for a connected node. */
  readonly lastHeardHostTime: number | null;
  /** The route of the status reply that told its versions; null for any other source. */
  readonly route: GraphRoute | null;
}

/** How one end of a link hears the other, from its neighbor table or its status reply. */
export interface LinkQuality {
  readonly rssi: number;
  readonly snr: number;
  /** Host time at which the panel learned it. */
  readonly hostTime: number;
}

/** A link between two neighbors; `first` sorts before `second`. */
export interface GraphLink {
  readonly first: NodeIdentifier;
  readonly second: NodeIdentifier;
  /** Null when the panel does not know how `first` hears `second`. */
  readonly firstHearsSecond: LinkQuality | null;
  readonly secondHearsFirst: LinkQuality | null;
}

export interface ConnectionGraph {
  /** Sorted by identifier. */
  readonly nodes: readonly GraphNode[];
  /** Sorted by `first`, then `second`. */
  readonly links: readonly GraphLink[];
}

/**
 * True when the VM of a node failed since its activation or since its last HELLO, as a graph node or a
 * neighbor record tells it.
 */
export function hasVirtualMachineTrouble(node: {
  readonly vmFault: VmFault | null;
  readonly vmFailing: boolean | null;
}): boolean {
  return node.vmFault !== null || node.vmFailing === true;
}

export function graphLinkKey(link: GraphLink): string {
  return linkKey(link.first, link.second);
}

/** The weaker direction of a link, which limits it; null when neither end reported it. */
export function weakerRssi(link: GraphLink): number | null {
  const values = [link.firstHearsSecond?.rssi, link.secondHearsFirst?.rssi].filter(
    (value): value is number => value !== undefined,
  );
  return values.length === 0 ? null : Math.min(...values);
}

interface NodeAccumulator {
  model: BoardModel | null;
  connected: boolean;
  source: GraphNodeSource;
  activeVersion: number | null;
  availableVersion: number | null;
  vmStateKnown: boolean;
  vmFault: VmFault | null;
  vmFailing: boolean | null;
  lastHeardHostTime: number | null;
  route: GraphRoute | null;
}

/** The last status reply of a node, with the connected node that received it. */
interface ReceivedReply {
  readonly record: RemoteNodeRecord;
  readonly requester: NodeIdentifier;
}

function linkKey(first: NodeIdentifier, second: NodeIdentifier): string {
  return `${first}:${second}`;
}

/** Keeps the freshest quality of each direction, keyed by "listener:speaker". */
function recordHearing(
  hearings: Map<string, LinkQuality>,
  listener: NodeIdentifier,
  speaker: NodeIdentifier,
  quality: LinkQuality,
): void {
  const key = linkKey(listener, speaker);
  const previous = hearings.get(key);
  if (previous === undefined || previous.hostTime <= quality.hostTime) {
    hearings.set(key, quality);
  }
}

/**
 * A node that some connected node hears or that answered a status request, from the freshest
 * neighbor record and the freshest status reply of it. Its versions are those of its HELLO when a
 * connected node heard one, because a node sends a HELLO as soon as a version changes; otherwise
 * those of its reply. The model and the state of its VM come only with a reply.
 */
function describeHeardNode(
  neighbor: NeighborRecord | undefined,
  reply: ReceivedReply | undefined,
): NodeAccumulator {
  const remote = reply?.record;
  const announcedByHello = neighbor !== undefined && neighbor.version !== null;
  const source: GraphNodeSource = announcedByHello || remote === undefined ? "neighbor" : "status";
  return {
    model: remote?.model ?? null,
    connected: false,
    source,
    activeVersion: announcedByHello ? neighbor.version : (remote?.version ?? null),
    availableVersion: announcedByHello
      ? neighbor.availableVersion
      : (remote?.availableVersion ?? null),
    vmStateKnown: remote !== undefined,
    vmFault: remote?.vmFault ?? null,
    vmFailing: remote?.vmFailing ?? null,
    lastHeardHostTime: Math.max(
      neighbor?.lastHeardHostTime ?? Number.NEGATIVE_INFINITY,
      remote?.lastHeardHostTime ?? Number.NEGATIVE_INFINITY,
    ),
    route:
      source === "status" && reply !== undefined
        ? { from: reply.requester, relays: reply.record.route }
        : null,
  };
}

function addListedNode(nodes: Map<NodeIdentifier, NodeAccumulator>, id: NodeIdentifier): void {
  if (!nodes.has(id)) {
    nodes.set(id, {
      model: null,
      connected: false,
      source: "neighbor_list",
      activeVersion: null,
      availableVersion: null,
      vmStateKnown: false,
      vmFault: null,
      vmFailing: null,
      lastHeardHostTime: null,
      route: null,
    });
  }
}

/**
 * Builds the graph from the states of the connected nodes at host time `now`. Neighbors that the
 * node would have dropped from its table (NEIGHBOR_EXPIRY_MILLISECONDS without packets), and remote
 * nodes without a status reply for REMOTE_NODE_EXPIRY_MILLISECONDS, are left out, with the links
 * and the nodes they alone brought in.
 */
export function buildConnectionGraph(
  connectedStates: readonly NodeState[],
  now: number,
): ConnectionGraph {
  const nodes = new Map<NodeIdentifier, NodeAccumulator>();
  const hearings = new Map<string, LinkQuality>();
  const identified = connectedStates.filter(
    (state): state is NodeState & { identifier: NodeIdentifier } => state.identifier !== null,
  );
  const connected = new Set(identified.map((state) => state.identifier));
  const heard = new Map<NodeIdentifier, NeighborRecord>();
  const replies = new Map<NodeIdentifier, ReceivedReply>();
  for (const state of identified) {
    for (const neighbor of state.neighbors) {
      if (isNeighborExpired(neighbor, now) || neighbor.id === state.identifier) {
        continue;
      }
      recordHearing(hearings, state.identifier, neighbor.id, {
        rssi: neighbor.rssi,
        snr: neighbor.snr,
        hostTime: neighbor.lastHeardHostTime,
      });
      // A record with versions is kept over one without them; between two alike, the fresher.
      const previous = heard.get(neighbor.id);
      const tellsMore = (previous?.version ?? null) === null && neighbor.version !== null;
      const tellsLess = (previous?.version ?? null) !== null && neighbor.version === null;
      if (
        previous === undefined ||
        tellsMore ||
        (!tellsLess && previous.lastHeardHostTime <= neighbor.lastHeardHostTime)
      ) {
        heard.set(neighbor.id, neighbor);
      }
    }
    for (const remote of state.remoteNodes) {
      if (isRemoteNodeExpired(remote, now) || remote.id === state.identifier) {
        continue;
      }
      const previous = replies.get(remote.id);
      if (previous === undefined || previous.record.lastHeardHostTime <= remote.lastHeardHostTime) {
        replies.set(remote.id, { record: remote, requester: state.identifier });
      }
    }
  }
  for (const state of identified) {
    nodes.set(state.identifier, {
      // A node that has not told its model yet may have told it to another connected node.
      model: state.model ?? replies.get(state.identifier)?.record.model ?? null,
      connected: true,
      source: "console",
      activeVersion: state.activeVersion,
      availableVersion: state.availableVersion,
      vmStateKnown: true,
      vmFault: state.faultSinceActivation,
      // The node does not report on its console whether it faulted since its last HELLO.
      vmFailing: null,
      lastHeardHostTime: null,
      route: null,
    });
  }
  for (const id of new Set([...heard.keys(), ...replies.keys()])) {
    if (!connected.has(id)) {
      nodes.set(id, describeHeardNode(heard.get(id), replies.get(id)));
    }
  }
  // How every node other than the connected ones hears its neighbors comes with its status reply.
  for (const { record } of replies.values()) {
    for (const report of record.reportedNeighbors) {
      if (report.id === record.id) {
        continue;
      }
      addListedNode(nodes, report.id);
      recordHearing(hearings, record.id, report.id, {
        rssi: report.rssi,
        snr: report.snr,
        hostTime: record.lastHeardHostTime,
      });
    }
  }
  const links = new Map<string, GraphLink>();
  for (const key of hearings.keys()) {
    const [listener = "", speaker = ""] = key.split(":");
    const [first, second] = listener < speaker ? [listener, speaker] : [speaker, listener];
    if (links.has(linkKey(first, second))) {
      continue;
    }
    links.set(linkKey(first, second), {
      first,
      second,
      firstHearsSecond: hearings.get(linkKey(first, second)) ?? null,
      secondHearsFirst: hearings.get(linkKey(second, first)) ?? null,
    });
  }
  return {
    nodes: [...nodes.entries()]
      .map(([id, node]) => ({ id, ...node }))
      .sort((left, right) => left.id.localeCompare(right.id)),
    links: [...links.values()].sort(
      (left, right) =>
        left.first.localeCompare(right.first) || left.second.localeCompare(right.second),
    ),
  };
}

/** Highest available version that some node of the graph announces; null when none is known. */
export function highestAvailableVersion(graph: ConnectionGraph): number | null {
  let highest: number | null = null;
  for (const node of graph.nodes) {
    if (node.availableVersion !== null) {
      highest = highest === null ? node.availableVersion : Math.max(highest, node.availableVersion);
    }
  }
  return highest;
}
