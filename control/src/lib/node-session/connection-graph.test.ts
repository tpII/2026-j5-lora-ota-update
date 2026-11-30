import { describe, expect, it } from "vite-plus/test";
import {
  RECEIVER_BOOT_HOST_TIME,
  SENDER_BOOT_HOST_TIME,
  UPDATE_ORIGIN_LOG,
  UPDATE_RECEIVER_LOG,
  UPDATE_VERSION,
  readFixtureEvents,
  type TimedConsoleEvent,
} from "$lib/testing/console-fixtures.ts";
import type { ConsoleEvent } from "$lib/console/console-event.ts";
import type { VmFault } from "$lib/vm/virtual-machine.ts";
import { REMOTE_NODE_EXPIRY_MILLISECONDS } from "$lib/nodes/status-request-schedule.ts";
import { buildConnectionGraph } from "./connection-graph.ts";
import { INITIAL_NODE_STATE, applyConsoleEvent, type NodeState } from "./node-state.ts";

function replayUntil(events: readonly TimedConsoleEvent[], hostTime: number): NodeState {
  return events
    .filter((entry) => entry.hostTime <= hostTime)
    .reduce(
      (state, { event, hostTime: time }) => applyConsoleEvent(state, event, time),
      INITIAL_NODE_STATE,
    );
}

const originEvents = readFixtureEvents(UPDATE_ORIGIN_LOG, SENDER_BOOT_HOST_TIME);
const receiverEvents = readFixtureEvents(UPDATE_RECEIVER_LOG, RECEIVER_BOOT_HOST_TIME);

function graphAt(relativeTime: number, connected: "both" | "origin" = "both") {
  const hostTime = SENDER_BOOT_HOST_TIME + relativeTime;
  const states = [replayUntil(originEvents, hostTime)];
  if (connected === "both") {
    states.push(replayUntil(receiverEvents, hostTime));
  }
  return buildConnectionGraph(states, hostTime);
}

function hello(source: string, available: number): ConsoleEvent {
  return {
    t: 1000,
    ev: "hello",
    src: source,
    epoch: 1,
    seq: 1,
    version: 0,
    available,
    rssi: -60,
    snr: 5,
    ferr: 0,
  };
}

/**
 * The status reply of a node that the connected node reaches through `route`; an empty route is
 * that of a neighbor.
 */
function statusReply(
  source: string,
  route: string[],
  active: number,
  available: number,
  neighbors: { id: string; rssi: number; snr: number }[],
  fault: VmFault | null = null,
): ConsoleEvent {
  return {
    t: 1000,
    ev: "status_reply",
    src: source,
    n: 7,
    route,
    rtt: null,
    model: "V4.3",
    version: active,
    available,
    vm_fault: fault,
    vm_failing: fault !== null,
    tx: 1,
    neighbors,
  };
}

describe("buildConnectionGraph", () => {
  it("joins two connected nodes with how each one hears the other", () => {
    const graph = graphAt(47_000);
    expect(graph.nodes.map((node) => [node.id, node.connected, node.source])).toEqual([
      ["3A7F", true, "console"],
      ["5C21", true, "console"],
    ]);
    expect(graph.links).toEqual([
      {
        first: "3A7F",
        second: "5C21",
        // Each direction comes from the neighbor table of the node that hears: 3A7F heard the
        // HELLO of 5C21 at 44 s, and 5C21 that of 3A7F at 46 s.
        firstHearsSecond: { rssi: -47, snr: 9.75, hostTime: SENDER_BOOT_HOST_TIME + 44_000 },
        secondHearsFirst: { rssi: -41.5, snr: 9.5, hostTime: SENDER_BOOT_HOST_TIME + 46_000 },
      },
    ]);
  });

  it("takes the versions of a connected node from its console", () => {
    const graph = graphAt(50_100);
    expect(graph.nodes.find((node) => node.id === "5C21")).toMatchObject({
      activeVersion: 0,
      availableVersion: UPDATE_VERSION,
    });
    expect(graph.nodes.find((node) => node.id === "3A7F")).toMatchObject({
      activeVersion: 0,
      availableVersion: 0,
    });
  });

  it("takes the versions of a node it does not reach from the HELLO heard by another", () => {
    const graph = graphAt(60_000, "origin");
    // A HELLO tells neither the model nor the state of the VM.
    expect(graph.nodes.find((node) => node.id === "3A7F")).toMatchObject({
      connected: false,
      source: "neighbor",
      model: null,
      activeVersion: 0,
      availableVersion: UPDATE_VERSION,
      vmStateKnown: false,
      vmFault: null,
      vmFailing: null,
      lastHeardHostTime: SENDER_BOOT_HOST_TIME + 59_000,
    });
  });

  it("takes the model and the VM of a neighbor from its status reply, and keeps the versions of its HELLO", () => {
    let state = INITIAL_NODE_STATE;
    for (const event of readFixtureEvents(UPDATE_ORIGIN_LOG, SENDER_BOOT_HOST_TIME).slice(0, 3)) {
      state = applyConsoleEvent(state, event.event, event.hostTime);
    }
    const now = SENDER_BOOT_HOST_TIME + 1000;
    state = applyConsoleEvent(state, hello("3A7F", 9), now);
    state = applyConsoleEvent(
      state,
      statusReply("3A7F", [], 0, 0, [], "division_by_zero"),
      now + 10,
    );
    expect(
      buildConnectionGraph([state], now + 10).nodes.find((node) => node.id === "3A7F"),
    ).toMatchObject({
      source: "neighbor",
      model: "V4.3",
      activeVersion: 0,
      availableVersion: 9,
      vmStateKnown: true,
      vmFault: "division_by_zero",
      vmFailing: true,
      lastHeardHostTime: now + 10,
      route: null,
    });
  });

  it("takes the versions of a neighbor heard without a HELLO from its status reply", () => {
    let state = INITIAL_NODE_STATE;
    for (const event of readFixtureEvents(UPDATE_ORIGIN_LOG, SENDER_BOOT_HOST_TIME).slice(0, 3)) {
      state = applyConsoleEvent(state, event.event, event.hostTime);
    }
    const now = SENDER_BOOT_HOST_TIME + 1000;
    const unannounced: ConsoleEvent = {
      t: 1000,
      ev: "neighbor",
      id: "3A7F",
      version: null,
      available: null,
      rssi: -60,
      snr: 5,
      age: 0,
    };
    state = applyConsoleEvent(state, unannounced, now);
    expect(
      buildConnectionGraph([state], now).nodes.find((node) => node.id === "3A7F"),
    ).toMatchObject({ source: "neighbor", activeVersion: null, availableVersion: null });
    state = applyConsoleEvent(state, statusReply("3A7F", [], 5, 6, []), now);
    expect(
      buildConnectionGraph([state], now).nodes.find((node) => node.id === "3A7F"),
    ).toMatchObject({
      source: "status",
      activeVersion: 5,
      availableVersion: 6,
      route: { from: "5C21", relays: [] },
    });
  });

  it("adds the nodes known only from neighbor lists, with unknown versions", () => {
    let state = INITIAL_NODE_STATE;
    for (const event of readFixtureEvents(UPDATE_ORIGIN_LOG, SENDER_BOOT_HOST_TIME).slice(0, 3)) {
      state = applyConsoleEvent(state, event.event, event.hostTime);
    }
    const now = SENDER_BOOT_HOST_TIME + 1000;
    state = applyConsoleEvent(state, hello("3A7F", 0), now);
    state = applyConsoleEvent(
      state,
      statusReply("3A7F", [], 0, 0, [
        { id: "5C21", rssi: -47, snr: 9 },
        { id: "9B04", rssi: -101, snr: -7.25 },
      ]),
      now,
    );
    const graph = buildConnectionGraph([state], now);
    expect(graph.nodes.map((node) => [node.id, node.source, node.availableVersion])).toEqual([
      ["3A7F", "neighbor", 0],
      ["5C21", "console", 0],
      ["9B04", "neighbor_list", null],
    ]);
    expect(graph.links.find((link) => link.second === "9B04")).toEqual({
      first: "3A7F",
      second: "9B04",
      firstHearsSecond: { rssi: -101, snr: -7.25, hostTime: now },
      secondHearsFirst: null,
    });
  });

  it("takes the versions and the route of a farther node from its status reply, and its links from its list", () => {
    let state = INITIAL_NODE_STATE;
    for (const event of readFixtureEvents(UPDATE_ORIGIN_LOG, SENDER_BOOT_HOST_TIME).slice(0, 3)) {
      state = applyConsoleEvent(state, event.event, event.hostTime);
    }
    const now = SENDER_BOOT_HOST_TIME + 1000;
    // 5C21 hears 3A7F, which hears 9B04, which hears 00C3: 9B04 and 00C3 reach the panel only by
    // the status replies that 3A7F relayed.
    state = applyConsoleEvent(state, hello("3A7F", 0), now);
    state = applyConsoleEvent(
      state,
      statusReply("3A7F", [], 0, 0, [{ id: "9B04", rssi: -98, snr: -4 }]),
      now,
    );
    state = applyConsoleEvent(
      state,
      statusReply("9B04", ["3A7F"], 7, 9, [
        { id: "3A7F", rssi: -97, snr: -3.5 },
        { id: "00C3", rssi: -80, snr: 2 },
      ]),
      now,
    );
    state = applyConsoleEvent(state, statusReply("00C3", ["3A7F", "9B04"], 7, 7, []), now);
    const graph = buildConnectionGraph([state], now);
    expect(
      graph.nodes.map((node) => [node.id, node.source, node.activeVersion, node.availableVersion]),
    ).toEqual([
      ["00C3", "status", 7, 7],
      ["3A7F", "neighbor", 0, 0],
      ["5C21", "console", 0, 0],
      ["9B04", "status", 7, 9],
    ]);
    expect(graph.nodes.map((node) => node.route)).toEqual([
      { from: "5C21", relays: ["3A7F", "9B04"] },
      null,
      null,
      { from: "5C21", relays: ["3A7F"] },
    ]);
    expect(graph.links.find((link) => link.first === "3A7F" && link.second === "9B04")).toEqual({
      first: "3A7F",
      second: "9B04",
      firstHearsSecond: { rssi: -98, snr: -4, hostTime: now },
      secondHearsFirst: { rssi: -97, snr: -3.5, hostTime: now },
    });
    expect(graph.links.find((link) => link.first === "00C3")).toMatchObject({
      second: "9B04",
      firstHearsSecond: null,
      secondHearsFirst: { rssi: -80, snr: 2 },
    });

    // A node heard directly keeps that source, which tells its link quality.
    const direct = applyConsoleEvent(state, statusReply("3A7F", [], 5, 5, []), now + 10);
    expect(
      buildConnectionGraph([direct], now + 10).nodes.find((node) => node.id === "3A7F"),
    ).toMatchObject({ source: "neighbor", activeVersion: 0, route: null });

    // A node stays for REMOTE_NODE_EXPIRY_MILLISECONDS after its last reply, longer than a
    // neighbor, and then leaves the graph. By then 5C21 has dropped 3A7F from its neighbors, so
    // 3A7F too is known only by its reply.
    const remoteNodesAt = (hostTime: number): string[] =>
      buildConnectionGraph([state], hostTime)
        .nodes.filter((node) => node.source === "status")
        .map((node) => node.id);
    expect(remoteNodesAt(now + REMOTE_NODE_EXPIRY_MILLISECONDS)).toEqual(["00C3", "3A7F", "9B04"]);
    expect(remoteNodesAt(now + REMOTE_NODE_EXPIRY_MILLISECONDS + 1)).toEqual([]);
  });

  it("leaves out the neighbors the node would have dropped", () => {
    const graph = buildConnectionGraph(
      [replayUntil(originEvents, SENDER_BOOT_HOST_TIME + 47_000)],
      SENDER_BOOT_HOST_TIME + 47_000 + 61_000,
    );
    expect(graph.nodes.map((node) => node.id)).toEqual(["5C21"]);
    expect(graph.links).toEqual([]);
  });

  it("ignores connections whose node is not identified yet", () => {
    expect(buildConnectionGraph([INITIAL_NODE_STATE], 0)).toEqual({ nodes: [], links: [] });
  });
});
