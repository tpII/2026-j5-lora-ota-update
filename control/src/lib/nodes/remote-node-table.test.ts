import { describe, expect, it } from "vite-plus/test";
import type { ConsoleEvent } from "$lib/console/console-event.ts";
import {
  INITIAL_NODE_STATE,
  applyConsoleEvent,
  type NodeState,
} from "$lib/node-session/node-state.ts";
import { NEIGHBOR_EXPIRY_MILLISECONDS } from "$lib/protocol/protocol-contract.ts";
import { findStatusReply, isRemoteNodeExpired } from "./remote-node-table.ts";
import { REMOTE_NODE_EXPIRY_MILLISECONDS } from "./status-request-schedule.ts";
import { listStatusRequestTargets } from "./status-request-targets.ts";

const NOW = 1_762_300_000_000;

function statusReply(
  source: string,
  route: string[],
  roundTrip: number | null,
  number = 7,
  neighbors: readonly string[] = ["00B2"],
): ConsoleEvent {
  return {
    t: 1000,
    ev: "status_reply",
    src: source,
    n: number,
    route,
    rtt: roundTrip,
    model: "V4.3",
    version: 3,
    available: 4,
    vm_fault: "division_by_zero",
    vm_failing: true,
    tx: 120,
    neighbors: neighbors.map((id) => ({ id, rssi: -70, snr: 6.25 })),
  };
}

function hello(source: string): ConsoleEvent {
  return {
    t: 900,
    ev: "hello",
    src: source,
    epoch: 1,
    seq: 1,
    version: 0,
    available: 0,
    rssi: -60,
    snr: 5,
    ferr: 0,
  };
}

function stateAfter(events: readonly [ConsoleEvent, number][]): NodeState {
  return events.reduce(
    (state, [event, hostTime]) => applyConsoleEvent(state, event, hostTime),
    INITIAL_NODE_STATE,
  );
}

describe("reduceRemoteNodeTable", () => {
  it("keeps the last status reply of each node, with its route", () => {
    const state = stateAfter([
      [statusReply("00D4", ["00B2", "00C3"], null), NOW],
      [statusReply("00C3", ["00B2"], null), NOW + 10],
      [statusReply("00D4", ["00E5"], null, 8), NOW + 20],
    ]);
    expect(state.remoteNodes).toEqual([
      expect.objectContaining({ id: "00C3", route: ["00B2"], lastHeardHostTime: NOW + 10 }),
      {
        id: "00D4",
        model: "V4.3",
        version: 3,
        availableVersion: 4,
        vmFault: "division_by_zero",
        vmFailing: true,
        transmitted: 120,
        route: ["00E5"],
        requestNumber: 8,
        lastHeardHostTime: NOW + 20,
        reportedNeighbors: [{ id: "00B2", rssi: -70, snr: 6.25 }],
      },
    ]);
    // A reply to a broadcast request measures no round trip.
    expect(state.directedStatusResults).toEqual([]);
  });

  it("records how the last directed request to each node ended", () => {
    const lost: ConsoleEvent = {
      t: 2000,
      ev: "status_lost",
      dst: "00D4",
      n: 9,
      hops: 3,
      timeout: 3156,
    };
    const state = stateAfter([
      [statusReply("00D4", ["00B2", "00C3"], 412_000), NOW],
      [statusReply("00B2", [], 61_000), NOW + 10],
      [lost, NOW + 20],
    ]);
    expect(state.directedStatusResults).toEqual([
      {
        outcome: "answered",
        node: "00B2",
        hostTime: NOW + 10,
        hops: 1,
        roundTripMicroseconds: 61_000,
      },
      { outcome: "lost", node: "00D4", hostTime: NOW + 20, hops: 3, timeoutMilliseconds: 3156 },
    ]);
    // The loss does not erase what the last reply told.
    expect(state.remoteNodes.map((node) => node.id)).toEqual(["00B2", "00D4"]);
  });

  it("forgets the remote nodes when the node boots, and expires them after the remote expiry", () => {
    const state = stateAfter([[statusReply("00D4", ["00B2"], null), NOW]]);
    const [remote] = state.remoteNodes;
    expect(remote).toBeDefined();
    expect(isRemoteNodeExpired(remote!, NOW + REMOTE_NODE_EXPIRY_MILLISECONDS)).toBe(false);
    expect(isRemoteNodeExpired(remote!, NOW + REMOTE_NODE_EXPIRY_MILLISECONDS + 1)).toBe(true);
    const boot: ConsoleEvent = {
      t: 12,
      ev: "boot",
      id: "00A1",
      model: "V2",
      epoch: 4,
      firmware: "0.2.0",
      protocol: 4,
      key: "default",
      operator_key: "default",
    };
    expect(applyConsoleEvent(state, boot, NOW + 30).remoteNodes).toEqual([]);
  });
});

describe("listStatusRequestTargets", () => {
  it("lists the neighbors, reached directly, and then the remote nodes by number of hops", () => {
    const state = stateAfter([
      [hello("00A7"), NOW],
      [hello("00B2"), NOW],
      [statusReply("00D4", ["00B2", "00C3"], 412_000), NOW + 10],
      [statusReply("00C3", ["00B2"], null), NOW + 20],
      // An older reply of the neighbor came through another node: the neighbor is asked directly.
      [statusReply("00B2", ["00E5"], null), NOW + 30],
    ]);
    expect(listStatusRequestTargets(state, NOW + 40)).toEqual([
      // A neighbor that has not answered yet: its HELLO tells its versions and nothing else.
      {
        id: "00A7",
        model: null,
        activeVersion: 0,
        availableVersion: 0,
        virtualMachine: null,
        route: [],
        hops: 1,
        lastReplyHostTime: null,
        lastDirected: null,
      },
      {
        id: "00B2",
        model: "V4.3",
        // The versions of a neighbor are those of its HELLO, which is fresher than its reply.
        activeVersion: 0,
        availableVersion: 0,
        virtualMachine: { vmFault: "division_by_zero", vmFailing: true },
        route: [],
        hops: 1,
        lastReplyHostTime: NOW + 30,
        lastDirected: null,
      },
      {
        id: "00C3",
        model: "V4.3",
        activeVersion: 3,
        availableVersion: 4,
        virtualMachine: { vmFault: "division_by_zero", vmFailing: true },
        route: ["00B2"],
        hops: 2,
        lastReplyHostTime: NOW + 20,
        lastDirected: null,
      },
      {
        id: "00D4",
        model: "V4.3",
        activeVersion: 3,
        availableVersion: 4,
        virtualMachine: { vmFault: "division_by_zero", vmFailing: true },
        route: ["00B2", "00C3"],
        hops: 3,
        lastReplyHostTime: NOW + 10,
        lastDirected: expect.objectContaining({ outcome: "answered", hops: 3 }),
      },
    ]);
  });

  it("reaches a node that never answered through the nearest node that lists it as a neighbor", () => {
    const heardBy = (source: string, route: string[], neighbors: string[]): ConsoleEvent =>
      statusReply(source, route, null, 7, neighbors);
    const state: NodeState = {
      ...stateAfter([
        [hello("F8CD"), NOW],
        // F8CD hears F604, whose own reply did not arrive, and the node that asks.
        [heardBy("F8CD", [], ["D6D8", "F604"]), NOW + 10],
        // A farther node lists it too: the shorter route wins.
        [heardBy("00C3", ["F8CD"], ["F8CD", "F604"]), NOW + 20],
      ]),
      identifier: "D6D8",
    };
    const targets = listStatusRequestTargets(state, NOW + 30);
    expect(targets.map((target) => target.id)).toEqual(["F8CD", "00C3", "F604"]);
    expect(targets[2]).toEqual({
      id: "F604",
      model: null,
      activeVersion: null,
      availableVersion: null,
      virtualMachine: null,
      route: ["F8CD"],
      hops: 2,
      lastReplyHostTime: null,
      lastDirected: null,
    });
    // A route never passes through the node it leads to: 00C3 is not a way to F8CD.
    expect(targets[0]).toMatchObject({ id: "F8CD", route: [], hops: 1 });
    // Once the reply of F8CD expires, nothing tells the way to F604.
    expect(
      listStatusRequestTargets(state, NOW + 20 + REMOTE_NODE_EXPIRY_MILLISECONDS + 1).map(
        (target) => target.id,
      ),
    ).toEqual([]);
  });

  it("finds the last status reply of a node until it expires", () => {
    const state = stateAfter([
      [hello("00B2"), NOW],
      [statusReply("00B2", [], null), NOW + 10],
    ]);
    expect(findStatusReply(state, "00B2", NOW + 20)).toMatchObject({
      model: "V4.3",
      vmFault: "division_by_zero",
      vmFailing: true,
      transmitted: 120,
      reportedNeighbors: [{ id: "00B2", rssi: -70, snr: 6.25 }],
    });
    expect(findStatusReply(state, "00C3", NOW + 20)).toBeNull();
    expect(
      findStatusReply(state, "00B2", NOW + 10 + REMOTE_NODE_EXPIRY_MILLISECONDS + 1),
    ).toBeNull();
  });

  it("leaves out the neighbors and the remote nodes that expired", () => {
    const state = stateAfter([
      [hello("00B2"), NOW],
      [statusReply("00C3", ["00B2"], null), NOW],
    ]);
    const afterNeighborExpiry = NOW + NEIGHBOR_EXPIRY_MILLISECONDS + 1;
    expect(listStatusRequestTargets(state, afterNeighborExpiry).map((target) => target.id)).toEqual(
      ["00C3"],
    );
    expect(listStatusRequestTargets(state, NOW + REMOTE_NODE_EXPIRY_MILLISECONDS + 1)).toEqual([]);
  });
});
