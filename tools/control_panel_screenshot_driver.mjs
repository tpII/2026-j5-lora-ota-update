// Drives a headless Chromium over the DevTools protocol through the simulation build of the control
// panel (control/simulation.html, whose simulated nodes come from
// control/src/lib/testing/simulated-node.ts) and takes the screenshots of the reports. The driver
// only clicks, waits for what the page shows and captures; it finds the elements by their
// data-testid attributes, which the components declare for it, and reads the state it waits for
// from data- attributes too (data-pinned on a node of the connection graph, data-outcome on a
// recorded run). The tabs it visits are those the page lists.
//
// Usage: node control_panel_screenshot_driver.mjs <panel URL> <output directory> <devtools port>
// Run it through capture_control_panel_screenshots.sh, which builds the panel and starts the
// servers. It exits with status 1 when the page reports an error.

import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const [, , pageUrl, outputDirectory, devtoolsPort = "9222"] = process.argv;
if (pageUrl === undefined || outputDirectory === undefined) {
  console.error(
    "usage: node control_panel_screenshot_driver.mjs <panel URL> <output directory> [port]",
  );
  process.exit(2);
}
mkdirSync(outputDirectory, { recursive: true });

const CONDITION_TIMEOUT_MILLISECONDS = 60_000;
const POLL_INTERVAL_MILLISECONDS = 100;

const DESKTOP = { width: 1280, height: 860, deviceScaleFactor: 2, mobile: false };
const TALL_DESKTOP = { width: 1280, height: 2600, deviceScaleFactor: 1, mobile: false };
const PHONE = { width: 390, height: 1400, deviceScaleFactor: 2, mobile: true };

const pause = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));

/** Waits until `check` returns a truthy value, and returns it. */
async function waitFor(description, check) {
  const deadline = Date.now() + CONDITION_TIMEOUT_MILLISECONDS;
  for (;;) {
    try {
      const value = await check();
      if (value) {
        return value;
      }
    } catch {
      // Not ready yet: the endpoint or the element does not exist.
    }
    if (Date.now() > deadline) {
      throw new Error(`timed out waiting for ${description}`);
    }
    await pause(POLL_INTERVAL_MILLISECONDS);
  }
}

// ---------------------------------------------------------------------------------------------
// DevTools protocol client

const target = await waitFor("the DevTools endpoint of Chromium", async () => {
  const targets = await (await fetch(`http://127.0.0.1:${devtoolsPort}/json`)).json();
  return targets.find((candidate) => candidate.type === "page");
});
await waitFor("the panel server", async () => (await fetch(pageUrl)).ok);

const socket = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((resolve, reject) => {
  socket.onopen = resolve;
  socket.onerror = reject;
});
let nextId = 0;
const pending = new Map();
const pageErrors = [];
socket.onmessage = (message) => {
  const reply = JSON.parse(message.data);
  if (reply.id !== undefined && pending.has(reply.id)) {
    pending.get(reply.id)(reply);
    pending.delete(reply.id);
  } else if (reply.method === "Runtime.exceptionThrown") {
    const details = reply.params.exceptionDetails;
    pageErrors.push(details.exception?.description ?? details.text);
  } else if (reply.method === "Runtime.consoleAPICalled" && reply.params.type === "error") {
    pageErrors.push(
      reply.params.args.map((argument) => argument.value ?? argument.description).join(" "),
    );
  }
};
function send(method, params = {}) {
  return new Promise((resolve) => {
    const id = ++nextId;
    pending.set(id, resolve);
    socket.send(JSON.stringify({ id, method, params }));
  });
}
async function evaluate(expression) {
  const reply = await send("Runtime.evaluate", {
    expression,
    awaitPromise: true,
    returnByValue: true,
  });
  if (reply.result?.exceptionDetails) {
    throw new Error("page script failed: " + JSON.stringify(reply.result.exceptionDetails));
  }
  return reply.result?.result?.value;
}

// ---------------------------------------------------------------------------------------------
// Page actions

const byTestId = (testId) => `[data-testid=${JSON.stringify(testId)}]`;
const elementExpression = (testId) =>
  `(() => { const e = document.querySelector(${JSON.stringify(byTestId(testId))}); if (!e) throw new Error("missing ${testId}"); return e; })()`;

const waitForPage = (description, expression) => waitFor(description, () => evaluate(expression));
const waitForElement = (testId) =>
  waitForPage(testId, `document.querySelector(${JSON.stringify(byTestId(testId))}) !== null`);
const waitForText = (testId, text) =>
  waitForPage(
    `${text} in ${testId}`,
    `(document.querySelector(${JSON.stringify(byTestId(testId))})?.textContent ?? "").includes(${JSON.stringify(text)})`,
  );

async function click(testId) {
  await waitForPage(
    `${testId} enabled`,
    `(() => { const e = ${elementExpression(testId)}; return !e.disabled; })()`,
  );
  await evaluate(`${elementExpression(testId)}.click(), true`);
}

async function setValue(testId, value) {
  await evaluate(`(() => {
    const e = ${elementExpression(testId)};
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(e, ${JSON.stringify(String(value))});
    e.dispatchEvent(new Event("input", { bubbles: true }));
    e.dispatchEvent(new Event("change", { bubbles: true }));
    return true;
  })()`);
}

async function submit(testId) {
  await evaluate(`${elementExpression(testId)}.requestSubmit(), true`);
}

async function centerOf(testId) {
  return evaluate(
    `(() => { const r = ${elementExpression(testId)}.getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 }; })()`,
  );
}

/** Waits until the force layout of the connection graph stops moving its nodes. */
async function waitForStableGraph() {
  const positions = `JSON.stringify([...document.querySelectorAll('[data-testid^="graph-node-"]')].map((e) => e.getAttribute("style")))`;
  let previous = null;
  await waitFor("a still connection graph", async () => {
    const current = await evaluate(positions);
    const still = current === previous;
    previous = current;
    return still;
  });
}

/** Waits until the page painted what changed, and the fonts are in. */
async function waitForPaint() {
  await evaluate(
    "document.fonts.ready.then(() => new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve(true)))))",
  );
}

async function screenshot(name) {
  await waitForPaint();
  const reply = await send("Page.captureScreenshot", {
    format: "png",
    captureBeyondViewport: false,
    fromSurface: true,
  });
  writeFileSync(join(outputDirectory, `${name}.png`), Buffer.from(reply.result.data, "base64"));
  console.log("wrote " + name + ".png");
}

const setViewport = (metrics) => send("Emulation.setDeviceMetricsOverride", metrics);
const scrollToTop = () => evaluate("window.scrollTo(0, 0), true");
/** Room between the sticky header of the panel and the section tabs, once scrolled to them. */
const SECTION_TABS_MARGIN_PIXELS = 17;

/** Scrolls so that the section tabs sit just under the sticky header of the panel. */
const scrollToSectionTabs = () =>
  evaluate(`(() => {
    const header = ${elementExpression("panel-header")}.getBoundingClientRect().height;
    const tabs = document.querySelector('[data-testid^="tab-"][role="tab"]');
    window.scrollTo(0, tabs.getBoundingClientRect().top + window.scrollY - header - ${SECTION_TABS_MARGIN_PIXELS});
    return true;
  })()`);

/** The keys of the tabs whose data-testid starts with `prefix`, in the order of the page. */
const tabKeys = (prefix) =>
  evaluate(
    `[...document.querySelectorAll('[data-testid^="${prefix}"][role="tab"]')].map((tab) => tab.dataset.testid.slice(${prefix.length}))`,
  );

async function openSection(key) {
  await click(`tab-${key}`);
  await waitForPage(
    `section ${key}`,
    `${elementExpression(`tab-${key}`)}.getAttribute("aria-selected") === "true"`,
  );
}

const moveMouse = (point, buttons = 0) =>
  send("Input.dispatchMouseEvent", {
    type: "mouseMoved",
    x: point.x,
    y: point.y,
    ...(buttons === 0 ? {} : { button: "left", buttons }),
  });

// ---------------------------------------------------------------------------------------------
// The tour

await send("Page.enable");
await send("Runtime.enable");
await send("Page.addScriptToEvaluateOnNewDocument", {
  source:
    "addEventListener('unhandledrejection', (event) => console.error('unhandled rejection: ' + String(event.reason)));",
});
await setViewport(DESKTOP);
await send("Page.navigate", { url: pageUrl });
await waitForElement("connect-serial");

// Both nodes, D6D8 over the serial port and F604 over WiFi, and the two nodes only D6D8 hears.
await click("connect-serial");
await waitForElement("node-card-D6D8");
await click("connect-wifi");
await waitForElement("node-card-F604");
await waitForText("neighbors-D6D8", "F604");
await waitForText("neighbors-F604", "D6D8");
for (const id of ["9C41", "B013", "E720"]) {
  await waitForElement(`graph-node-${id}`);
}
await waitForStableGraph();
await scrollToTop();
await screenshot("top-desktop");

// Every section acts on the node chosen in the node strip: D6D8, the node behind the serial port.
await click("node-card-D6D8");
await openSection("network");
await setValue("echo-destination", "F604");
await submit("echo-form");
await waitForText("echo-results-D6D8", "F604");

// A run of 60 packets back to back, from the power sweep of the measurements tab, waited for until
// a receiver records it complete.
await openSection("measurements");
await click("measurement-tab-power-sweep");
await setValue("run-count", 60);
await submit("run-form");
await waitForPage(
  "a complete run in recorded-runs",
  `document.querySelector(${JSON.stringify(`${byTestId("recorded-runs")} [data-outcome="complete"]`)}) !== null`,
);
await scrollToTop();
await waitForStableGraph();
await screenshot("00-top");

// The tooltip of a node heard only by D6D8. A HELLO that arrives meanwhile can move the node away
// from the pointer, which hides the tooltip, even for one frame while the pointer is still over
// it. The page draws a new tooltip element each time it shows one, so the capture counts only when
// the tooltip seen before it is still the one on the page afterwards; else the pointer follows the
// node and tries again.
const tooltipExpression = `document.querySelector(${JSON.stringify(byTestId("graph-tooltip"))})`;
for (let attempt = 1; ; attempt += 1) {
  await moveMouse(await centerOf("graph-node-9C41"));
  await waitForStableGraph();
  await waitForPage(
    "the graph tooltip",
    `(window.capturedTooltip = ${tooltipExpression}) !== null`,
  );
  await screenshot("01-hover");
  if (await evaluate(`${tooltipExpression} === window.capturedTooltip`)) {
    break;
  }
  if (attempt === 5) {
    throw new Error("the graph tooltip does not stay");
  }
}
await moveMouse({ x: 5, y: 5 });

// B013 dragged to the left side and pinned there.
const b013 = await centerOf("graph-node-B013");
const grab = { x: b013.x, y: b013.y - 10 };
await moveMouse(grab);
await send("Input.dispatchMouseEvent", {
  type: "mousePressed",
  ...grab,
  button: "left",
  clickCount: 1,
});
for (let step = 1; step <= 12; step += 1) {
  await moveMouse({ x: grab.x - step * 40, y: grab.y + step * 6 }, 1);
}
await send("Input.dispatchMouseEvent", {
  type: "mouseReleased",
  x: grab.x - 480,
  y: grab.y + 72,
  button: "left",
  clickCount: 1,
});
await waitForPage(
  "B013 pinned",
  `${elementExpression("graph-node-B013")}.dataset.pinned === "true"`,
);
await moveMouse({ x: 5, y: 5 });
await waitForStableGraph();
await screenshot("03-dragged");

// Each section, on a viewport tall enough for its content.
await setViewport(TALL_DESKTOP);
for (const key of await tabKeys("tab-")) {
  await openSection(key);
  await scrollToSectionTabs();
  await screenshot("tab-" + key);
}

await setViewport(PHONE);
await scrollToTop();
await waitForStableGraph();
await screenshot("02-mobile");

await setViewport(TALL_DESKTOP);
// The test whose tab is selected, the power sweep that the run above opened, is already in the
// capture of the measurements tab.
const measurementTests = [];
for (const test of await tabKeys("measurement-tab-")) {
  if (
    !(await evaluate(
      `${elementExpression(`measurement-tab-${test}`)}.getAttribute("aria-selected") === "true"`,
    ))
  ) {
    measurementTests.push(test);
  }
}
for (const test of measurementTests) {
  await openSection("measurements");
  await click(`measurement-tab-${test}`);
  await scrollToSectionTabs();
  await screenshot("tab-measurements-" + test);
}

await click("node-card-F604");
await openSection("network");
await scrollToSectionTabs();
await screenshot("tab-network-F604");

socket.close();
if (pageErrors.length > 0) {
  console.error("page errors:\n" + pageErrors.join("\n"));
  process.exit(1);
}
process.exit(0);
