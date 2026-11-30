/**
 * Console sessions written by hand in the format of docs/protocol/console.md, for the tests that
 * need a whole session with its timing: a node, a run and an update seen from both nodes. They were
 * not recorded from boards. Every event in them has the fields the firmware writes for that event
 * in its host tests (firmware/protocol/test-vectors/firmware-console-lines.jsonl), which
 * console-fixtures.test.ts checks; the session of 3A7F also holds lines no firmware writes, for the
 * parser. Node 3A7F is a V4.3 and node 5C21 a V2, both with firmware 0.2.0; the clock of 3A7F runs
 * 10001 ms ahead of the clock of 5C21.
 */
import type { ConsoleEvent, NodeIdentifier } from "$lib/console/console-event.ts";
import { parseConsoleLine } from "$lib/console/console-line-parser.ts";
import type { NodeConsoleEvent } from "$lib/measurements/event-journal.ts";
import signedImageVector from "../../../../firmware/protocol/test-vectors/signed-image.json";
import nodeSessionLog from "./fixtures/node-3a7f-session.log?raw";
import receiverRunLog from "./fixtures/run-receiver-3a7f.log?raw";
import senderRunLog from "./fixtures/run-sender-5c21.log?raw";
import updateOriginLog from "./fixtures/update-origin-5c21.log?raw";
import updateReceiverLog from "./fixtures/update-receiver-3a7f.log?raw";

/**
 * Boot, presence, status, echoes and errors of node 3A7F, with the ROM text of a reset, an event
 * and an error reason of a newer firmware, a truncated event and malformed lines.
 */
export const NODE_SESSION_LOG: string = nodeSessionLog;

/** Node 5C21 transmitting runs 3, 4 and 5. */
export const SENDER_RUN_LOG: string = senderRunLog;

/** Node 3A7F receiving runs 3 and 4 of node 5C21; it hears nothing of run 5. */
export const RECEIVER_RUN_LOG: string = receiverRunLog;

/**
 * Node 5C21, the origin of an update: the operator consults its status, sets fragments of 32
 * bytes, loads the image of the test vector (4 fragments), repairs the fragment 1 that 3A7F
 * reports missing and, 20 s later, activates the version and consults the status again. Same
 * clocks as the runs.
 */
export const UPDATE_ORIGIN_LOG: string = updateOriginLog;

/**
 * Node 3A7F during the same update: it answers `status` before the load, loses fragment 1,
 * reports it, completes the image, sends its own burst once and activates the version with the
 * HELLO of 5C21. Afterwards it answers `program` and `status` and rejects a forged image of node
 * 9B04. The `status` events before and after the update give the `tx` counters of M2, which a
 * HELLO does not carry.
 */
export const UPDATE_RECEIVER_LOG: string = updateReceiverLog;

/** Version of the update: the version of the signed image vector. */
export const UPDATE_VERSION = signedImageVector.version;

/** Host time, in milliseconds since 1970, at which node 5C21 booted. */
export const SENDER_BOOT_HOST_TIME = 1_759_850_000_000;

/** Host time at which node 3A7F booted, so that both clocks agree on the host. */
export const RECEIVER_BOOT_HOST_TIME = SENDER_BOOT_HOST_TIME - 10_001;

/** Host time at which the panel sent `load_image` to 5C21 in the update sessions. */
export const UPDATE_LOAD_HOST_TIME = SENDER_BOOT_HOST_TIME + 50_000;

/** Host time at which the panel sent `activate` to 5C21 in the update sessions. */
export const UPDATE_ACTIVATE_HOST_TIME = SENDER_BOOT_HOST_TIME + 70_000;

export function splitFixtureLines(text: string): string[] {
  return text.split("\n").filter((line) => line.length > 0);
}

export interface TimedConsoleEvent {
  readonly event: ConsoleEvent;
  readonly hostTime: number;
}

/** Events of a session, timed on the host as if the node booted at `bootHostTime`. */
export function readFixtureEvents(text: string, bootHostTime: number): TimedConsoleEvent[] {
  const events: TimedConsoleEvent[] = [];
  for (const line of splitFixtureLines(text)) {
    const parsed = parseConsoleLine(line);
    if (parsed.kind === "event") {
      events.push({ event: parsed.event, hostTime: bootHostTime + parsed.event.t });
    }
  }
  return events;
}

/** The events of one node, attributed to it as the event journal keeps them. */
export function nodeConsoleEventsOf(
  node: NodeIdentifier,
  events: Iterable<TimedConsoleEvent>,
): NodeConsoleEvent[] {
  return [...events].map(({ event, hostTime }) => ({ node, hostTime, event }));
}
