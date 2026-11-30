import { describe, expect, it } from "vite-plus/test";
import type { GraphNode } from "./connection-graph.ts";
import { hasVirtualMachineTrouble } from "./connection-graph.ts";
import {
  describeHearing,
  describeLastHeard,
  describeRelays,
  describeRoute,
  describeVirtualMachine,
} from "./connection-graph-descriptions.ts";

const HEARD: GraphNode = {
  id: "5C21",
  model: "V2",
  connected: false,
  source: "neighbor",
  activeVersion: 0,
  availableVersion: 0,
  vmStateKnown: true,
  vmFault: null,
  vmFailing: false,
  lastHeardHostTime: 1_000,
  route: null,
};

describe("describeVirtualMachine", () => {
  it("tells the last fault since the activation and a fault since the last HELLO", () => {
    expect(describeVirtualMachine(HEARD)).toBe("sin fallas");
    expect(describeVirtualMachine({ ...HEARD, vmFault: "division_by_zero", vmFailing: true })).toBe(
      "última falla: división por cero; falló desde su último HELLO",
    );
  });

  it("knows nothing of a node without a status reply", () => {
    // A neighbor heard by its HELLO, or a node that only another one lists.
    expect(describeVirtualMachine({ ...HEARD, vmStateKnown: false, vmFailing: null })).toBe(
      "sin datos",
    );
    expect(
      describeVirtualMachine({
        ...HEARD,
        source: "neighbor_list",
        vmStateKnown: false,
        vmFailing: null,
      }),
    ).toBe("sin datos");
  });
});

describe("describeRoute", () => {
  it("names the node that asked and the nodes the reply came back through", () => {
    expect(describeRelays([])).toBe("directa");
    expect(describeRelays(["C3A1", "D6D8"])).toBe("C3A1 → D6D8");
    expect(describeRoute({ from: "5C21", relays: [] })).toBe("directa desde 5C21");
    expect(describeRoute({ from: "5C21", relays: ["C3A1", "D6D8"] })).toBe(
      "desde 5C21 vía C3A1 → D6D8",
    );
  });
});

describe("hasVirtualMachineTrouble", () => {
  it("flags a fault since the activation or since the last HELLO", () => {
    expect(hasVirtualMachineTrouble(HEARD)).toBe(false);
    expect(hasVirtualMachineTrouble({ vmFault: "stack_overflow", vmFailing: false })).toBe(true);
    expect(hasVirtualMachineTrouble({ vmFault: null, vmFailing: true })).toBe(true);
    expect(hasVirtualMachineTrouble({ vmFault: null, vmFailing: null })).toBe(false);
  });
});

describe("describeHearing", () => {
  it("writes the RSSI and the SNR, or that there is no data", () => {
    expect(describeHearing({ rssi: -71.5, snr: 6.25, hostTime: 0 })).toBe("-71,5 dBm · 6,25 dB");
    expect(describeHearing(null)).toBe("sin datos");
  });
});

describe("describeLastHeard", () => {
  it("tells how long ago the panel heard of the node", () => {
    expect(describeLastHeard({ ...HEARD, connected: true }, 9_000)).toBe("consola abierta");
    expect(describeLastHeard(HEARD, 6_000)).toBe("hace 5 s");
    expect(describeLastHeard({ ...HEARD, lastHeardHostTime: null }, 6_000)).toBe("—");
  });
});
