import { describe, expect, it } from "vite-plus/test";
import {
  RECEIVER_BOOT_HOST_TIME,
  SENDER_BOOT_HOST_TIME,
  UPDATE_ACTIVATE_HOST_TIME,
  UPDATE_LOAD_HOST_TIME,
  UPDATE_ORIGIN_LOG,
  UPDATE_RECEIVER_LOG,
  UPDATE_VERSION,
  nodeConsoleEventsOf,
  readFixtureEvents,
} from "$lib/testing/console-fixtures.ts";
import type { ConsoleEvent } from "$lib/console/console-event.ts";
import type { NodeConsoleEvent } from "$lib/measurements/event-journal.ts";
import { computeUpdateMetrics } from "./update-metrics.ts";

const S = SENDER_BOOT_HOST_TIME;

const originEvents = nodeConsoleEventsOf(
  "5C21",
  readFixtureEvents(UPDATE_ORIGIN_LOG, SENDER_BOOT_HOST_TIME),
);
const receiverEvents = nodeConsoleEventsOf(
  "3A7F",
  readFixtureEvents(UPDATE_RECEIVER_LOG, RECEIVER_BOOT_HOST_TIME),
);

function measure(
  events: readonly NodeConsoleEvent[],
  activate: number | null = UPDATE_ACTIVATE_HOST_TIME,
) {
  return computeUpdateMetrics({
    version: UPDATE_VERSION,
    loadHostTime: UPDATE_LOAD_HOST_TIME,
    activateHostTime: activate,
    events,
  });
}

describe("computeUpdateMetrics with both consoles", () => {
  const metrics = measure([...receiverEvents, ...originEvents]);

  it("takes the graph from the events and the origin from the console load", () => {
    expect(metrics.nodes).toEqual(["3A7F", "5C21"]);
    expect(metrics.origin).toBe("5C21");
  });

  it("measures M1 and its distribution and activation phases", () => {
    expect(metrics.convergence.distribution).toEqual({
      startHostTime: UPDATE_LOAD_HOST_TIME,
      endHostTime: S + 50_195,
      milliseconds: 195,
      pendingNodes: [],
    });
    expect(metrics.convergence.total).toMatchObject({
      endHostTime: S + 70_021,
      milliseconds: 20_021,
    });
    expect(metrics.convergence.activation).toMatchObject({
      startHostTime: UPDATE_ACTIVATE_HOST_TIME,
      milliseconds: 21,
    });
    expect(metrics.convergence.nodes).toEqual([
      { id: "3A7F", availableHostTime: S + 50_195, activeHostTime: S + 70_021 },
      { id: "5C21", availableHostTime: S + 50_010, activeHostTime: S + 70_005 },
    ]);
  });

  it("measures M2 from the counters of status, which a HELLO does not carry", () => {
    const { efficiency } = metrics;
    // The operator consulted both nodes before the load and after the activation.
    expect(efficiency.nodes).toEqual([
      {
        id: "3A7F",
        startCount: 10,
        startHostTime: S + 46_999,
        startsAfterLoad: false,
        endCount: 18,
        endHostTime: S + 81_000,
        transmitted: 8,
      },
      {
        id: "5C21",
        startCount: 9,
        startHostTime: S + 47_000,
        startsAfterLoad: false,
        endCount: 17,
        endHostTime: S + 71_000,
        transmitted: 8,
      },
    ]);
    expect(efficiency).toMatchObject({ transmitted: 16, fragmentCount: 4, minimum: 4, ratio: 4 });
    expect(efficiency.transferFrames).toEqual({
      fragments: 9,
      reports: 1,
      countedNodes: ["3A7F", "5C21"],
      complete: true,
    });
  });

  it("measures M3 for the receiver", () => {
    expect(metrics.receivers).toEqual([
      {
        id: "3A7F",
        connected: true,
        firstReport: {
          hostTime: S + 50_131,
          fragmentCount: 4,
          missing: [1],
          seenAs: "report_sent",
        },
        missingPercent: 25,
        repairRounds: 1,
        observedReports: 1,
        image: { hostTime: S + 50_195, fragments: 4, reports: 1, durationMilliseconds: 137 },
      },
    ]);
  });
});

describe("computeUpdateMetrics with the origin console only", () => {
  const metrics = measure(originEvents);

  it("relies on the HELLO of the receiver", () => {
    expect(metrics.convergence.distribution.milliseconds).toBe(216);
    expect(metrics.convergence.total.milliseconds).toBe(20_041);
    expect(metrics.efficiency.transferFrames).toMatchObject({
      fragments: 5,
      reports: 0,
      complete: false,
    });
  });

  it("takes the first report from the report the origin received", () => {
    expect(metrics.receivers).toEqual([
      {
        id: "3A7F",
        connected: false,
        firstReport: {
          hostTime: S + 50_164,
          fragmentCount: 4,
          missing: [1],
          seenAs: "report_received",
        },
        missingPercent: 25,
        repairRounds: null,
        observedReports: 1,
        image: null,
      },
    ]);
  });
});

describe("computeUpdateMetrics before the update ends", () => {
  it("names the nodes the phases still wait for", () => {
    const until = S + 50_100;
    const metrics = measure(
      [...originEvents, ...receiverEvents].filter((entry) => entry.hostTime <= until),
      null,
    );
    expect(metrics.convergence.distribution).toMatchObject({
      endHostTime: null,
      milliseconds: null,
      pendingNodes: ["3A7F"],
    });
    expect(metrics.convergence.total.pendingNodes).toEqual(["3A7F", "5C21"]);
    expect(metrics.convergence.activation).toBeNull();
    expect(metrics.receivers[0]).toMatchObject({ firstReport: null, missingPercent: null });
  });

  it("counts a node whose version is never heard as pending", () => {
    const metrics = computeUpdateMetrics({
      version: UPDATE_VERSION,
      loadHostTime: UPDATE_LOAD_HOST_TIME,
      activateHostTime: UPDATE_ACTIVATE_HOST_TIME,
      events: [...originEvents, ...receiverEvents],
      nodes: ["3A7F", "5C21", "9B04"],
    });
    expect(metrics.convergence.total).toMatchObject({ endHostTime: null, pendingNodes: ["9B04"] });
    expect(metrics.efficiency).toMatchObject({ transmitted: null, minimum: 8, ratio: null });
    expect(metrics.receivers.map((receiver) => receiver.id)).toEqual(["3A7F", "9B04"]);
  });
});

describe("computeUpdateMetrics edge cases", () => {
  function event(node: string, hostTime: number, value: ConsoleEvent): NodeConsoleEvent {
    return { node, hostTime, event: value };
  }

  function hello(src: string, t: number, version: number, available: number): ConsoleEvent {
    return {
      t,
      ev: "hello",
      src,
      epoch: 1,
      seq: 1,
      version,
      available,
      rssi: -50,
      snr: 8,
      ferr: 0,
    };
  }

  function neighbor(
    id: string,
    t: number,
    version: number,
    available: number,
    age: number,
  ): ConsoleEvent {
    return { t, ev: "neighbor", id, version, available, rssi: -50, snr: 8, age };
  }

  function status(id: string, t: number, tx: number, epoch = 1): ConsoleEvent {
    return { t, ev: "status", id, model: "V2", epoch, tx, rx: 0, dropped: 0, heap: 200000 };
  }

  it("adds the packets of a connected node that rebooted during the update", () => {
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: null,
      fragmentCount: 5,
      nodes: ["0001", "0002"],
      events: [
        event("0002", 500, status("0002", 500, 40)),
        event("0002", 2000, status("0002", 2000, 45)),
        // 0002 reboots: its epoch grows and its counter starts again.
        event("0002", 3000, status("0002", 3000, 3, 2)),
        event("0002", 4000, status("0002", 4000, 10, 2)),
      ],
    });
    expect(metrics.efficiency.nodes.find((node) => node.id === "0002")).toMatchObject({
      startCount: 40,
      endCount: 10,
      transmitted: 15,
    });
  });

  it("takes no counter from a HELLO or from a neighbor entry, which carry none", () => {
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: null,
      fragmentCount: 5,
      nodes: ["000A", "000C"],
      events: [
        event("000C", 500, hello("000A", 500, 0, 0)),
        event("000C", 900, status("000C", 900, 30)),
        event("000C", 2010, neighbor("000A", 2010, 0, 0, 1110)),
        event("000C", 3000, hello("000A", 3000, 9, 9)),
        event("000C", 3100, status("000C", 3100, 42)),
      ],
    });
    expect(metrics.efficiency.nodes).toEqual([
      {
        id: "000A",
        startCount: null,
        startHostTime: null,
        startsAfterLoad: true,
        endCount: null,
        endHostTime: null,
        transmitted: null,
      },
      expect.objectContaining({ id: "000C", startCount: 30, endCount: 42, transmitted: 12 }),
    ]);
    // Without the counter of every node there is no total.
    expect(metrics.efficiency.transmitted).toBeNull();
  });

  it("does not let a stale neighbor entry undo a fresher activation", () => {
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: 2000,
      nodes: ["000A", "000C"],
      events: [
        event("000C", 1500, hello("000A", 1500, 0, 9)),
        event("000C", 1500, hello("000C", 1500, 0, 9)),
        event("000C", 2100, hello("000A", 2100, 9, 9)),
        // The entry dates from the HELLO at 1500, before the activation.
        event("000C", 2200, neighbor("000A", 2200, 0, 9, 700)),
        event("000C", 2300, hello("000C", 2300, 9, 9)),
      ],
    });
    expect(metrics.convergence.total.endHostTime).toBe(2300);
  });

  it("keeps a finished update closed when a node appears afterwards", () => {
    const events = [
      event("000A", 1000, hello("000B", 1000, 0, 0)),
      event("000B", 1100, hello("000A", 1100, 0, 9)),
      event("000A", 1500, hello("000B", 1500, 0, 9)),
      event("000B", 2000, hello("000A", 2000, 9, 9)),
      event("000A", 2100, hello("000B", 2100, 9, 9)),
      // 000D shows up later and only ever receives version 10.
      event("000A", 9000, hello("000B", 9000, 9, 9)),
      event("000B", 9100, hello("000D", 9100, 0, 10)),
    ];
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: null,
      events,
    });
    expect(metrics.nodes).toEqual(["000A", "000B"]);
    expect(metrics.convergence.total).toMatchObject({
      endHostTime: 2100,
      milliseconds: 1100,
      pendingNodes: [],
    });
  });

  it("leaves out the events after the next update and the nodes that expired", () => {
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: null,
      endHostTime: 100_000,
      events: [
        event("000A", 1000, hello("000E", 1000, 0, 0)),
        event("000A", 1100, hello("000B", 1100, 0, 9)),
        event("000B", 1200, hello("000A", 1200, 0, 9)),
        event("000B", 80_000, hello("000A", 80_000, 9, 9)),
        event("000A", 80_100, hello("000B", 80_100, 9, 9)),
        event("000A", 100_000, hello("000B", 100_000, 0, 10)),
      ],
    });
    // 000E was last heard more than the neighbor expiry before the convergence.
    expect(metrics.nodes).toEqual(["000A", "000B"]);
    expect(metrics.convergence.total.endHostTime).toBe(80_100);
    expect(metrics.convergence.nodes.find((node) => node.id === "000B")?.activeHostTime).toBe(
      80_100,
    );
  });

  function statusReply(
    src: string,
    t: number,
    version: number,
    available: number,
    tx: number,
    route: readonly string[],
    neighbors: readonly string[] = [],
  ): ConsoleEvent {
    return {
      t,
      ev: "status_reply",
      src,
      n: 1,
      route: [...route],
      rtt: null,
      model: "V2",
      version,
      available,
      vm_fault: null,
      vm_failing: false,
      tx,
      neighbors: neighbors.map((id) => ({ id, rssi: -50, snr: 8 })),
    };
  }

  it("waits for the nodes that only answer status requests, and counts their packets", () => {
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: null,
      fragmentCount: 5,
      events: [
        event("000A", 500, status("000A", 500, 10)),
        event("000A", 600, hello("000B", 600, 0, 0)),
        event("000A", 700, statusReply("000C", 700, 0, 0, 30, ["000B"], ["000B"])),
        event("000A", 1100, status("000A", 1100, 16)),
        event("000A", 1200, hello("000B", 1200, 0, 9)),
        event("000A", 5000, hello("000B", 5000, 9, 9)),
        event("000A", 5100, status("000A", 5100, 18)),
        // 000C answers every 30 s: its last reply is older than the neighbor expiry when the
        // next one tells that it runs the version.
        event("000A", 95_000, hello("000B", 95_000, 9, 9)),
        event("000A", 95_100, status("000A", 95_100, 25)),
        event("000A", 95_200, statusReply("000C", 95_200, 9, 9, 41, ["000B"], ["000B"])),
      ],
    });
    expect(metrics.nodes).toEqual(["000A", "000B", "000C"]);
    // 000A never tells its versions here, so the update stays open for it alone.
    expect(metrics.convergence.total.pendingNodes).toEqual(["000A"]);
    expect(metrics.convergence.nodes.find((node) => node.id === "000C")).toEqual({
      id: "000C",
      availableHostTime: 95_200,
      activeHostTime: 95_200,
    });
    expect(metrics.efficiency.nodes.find((node) => node.id === "000C")).toMatchObject({
      startCount: 30,
      endCount: 41,
      transmitted: 11,
    });
  });

  it("takes a lower counter in a status reply as a reboot of the node", () => {
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: null,
      fragmentCount: 5,
      nodes: ["000A", "000C"],
      events: [
        event("000A", 500, statusReply("000C", 500, 0, 0, 40, ["000B"])),
        event("000A", 2000, statusReply("000C", 2000, 0, 0, 45, ["000B"])),
        // 000C reboots: a status reply carries no epoch, but its counter starts again.
        event("000A", 3000, statusReply("000C", 3000, 0, 0, 3, ["000B"])),
        event("000A", 4000, statusReply("000C", 4000, 9, 9, 10, ["000B"])),
      ],
    });
    expect(metrics.efficiency.nodes.find((node) => node.id === "000C")).toMatchObject({
      startCount: 40,
      endCount: 10,
      transmitted: 15,
    });
  });

  it("counts no loss for a receiver whose image needed no report", () => {
    const metrics = computeUpdateMetrics({
      version: 9,
      loadHostTime: 1000,
      activateHostTime: null,
      nodes: ["0001", "0002"],
      events: [
        event("0001", 1001, {
          t: 1,
          ev: "image",
          version: 9,
          size: 20,
          image_size: 93,
          via: "console",
          src: null,
          fragments: 0,
          reports: 0,
          duration: 0,
        }),
        event("0002", 1100, {
          t: 1,
          ev: "image",
          version: 9,
          size: 20,
          image_size: 93,
          via: "radio",
          src: "0001",
          fragments: 1,
          reports: 0,
          duration: 12,
        }),
      ],
    });
    expect(metrics.origin).toBe("0001");
    expect(metrics.receivers).toEqual([
      expect.objectContaining({
        id: "0002",
        missingPercent: 0,
        repairRounds: 0,
        firstReport: null,
      }),
    ]);
    expect(metrics.convergence.distribution.milliseconds).toBe(100);
  });
});
