import { describe, expect, it } from "vite-plus/test";
import type { ConsoleEvent } from "$lib/console/console-event.ts";
import { INITIAL_NODE_STATE, applyConsoleEvent } from "$lib/node-session/node-state.ts";
import {
  REMOTE_NODE_EXPIRY_MILLISECONDS,
  STATUS_REQUEST_PERIOD_MILLISECONDS,
  findStatusRequestObstacle,
  isStatusRequestDue,
} from "./status-request-schedule.ts";

const NOW = 1_762_300_000_000;

function stateAfter(...events: ConsoleEvent[]) {
  return events.reduce((state, event) => applyConsoleEvent(state, event, NOW), INITIAL_NODE_STATE);
}

const PRESENCE_ON: ConsoleEvent = { t: 10, ev: "presence", state: "on", remaining: null };
const PRESENCE_OFF: ConsoleEvent = { t: 20, ev: "presence", state: "off", remaining: 60 };
const RUN_START: ConsoleEvent = {
  t: 30,
  ev: "run_start",
  run: 1,
  count: 10,
  size: 16,
  interval: 0,
};

describe("isStatusRequestDue", () => {
  it("asks a node that was never asked, and then once per period", () => {
    expect(isStatusRequestDue(null, NOW)).toBe(true);
    expect(isStatusRequestDue(NOW, NOW)).toBe(false);
    expect(isStatusRequestDue(NOW, NOW + STATUS_REQUEST_PERIOD_MILLISECONDS - 1)).toBe(false);
    expect(isStatusRequestDue(NOW, NOW + STATUS_REQUEST_PERIOD_MILLISECONDS)).toBe(true);
  });

  it("keeps a remote node for three unanswered requests and the margin of their replies", () => {
    expect(REMOTE_NODE_EXPIRY_MILLISECONDS).toBe(100_000);
  });
});

describe("findStatusRequestObstacle", () => {
  it("lets a node that emits its HELLO messages take a request", () => {
    expect(findStatusRequestObstacle(stateAfter(PRESENCE_ON), false)).toBeNull();
  });

  it("waits for the node to tell whether it holds its HELLO messages", () => {
    expect(findStatusRequestObstacle(INITIAL_NODE_STATE, false)).toBe("unreported");
  });

  it("holds the request back during a radio test, a run of the node or a hold of its HELLO", () => {
    expect(findStatusRequestObstacle(stateAfter(PRESENCE_ON), true)).toBe("test");
    expect(findStatusRequestObstacle(stateAfter(PRESENCE_ON, RUN_START), false)).toBe("run");
    expect(findStatusRequestObstacle(stateAfter(PRESENCE_OFF), false)).toBe("presence");
  });
});
