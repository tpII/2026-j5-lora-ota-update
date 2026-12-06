#!/usr/bin/env bash
# Builds the simulation build of the control panel (control/vite.simulation.config.ts), serves it
# locally and drives a headless Chromium with two simulated nodes to take the screenshots used in
# the reports. Output: docs/tmp/screenshots/*.png (or $1). The driver waits for the servers and for
# what the page shows, and fails when the page reports an error.
set -euo pipefail

REPOSITORY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIRECTORY="${1:-${REPOSITORY}/docs/tmp/screenshots}"
HTTP_PORT="${HTTP_PORT:-4173}"
DEVTOOLS_PORT="${DEVTOOLS_PORT:-9222}"
CHROMIUM="${CHROMIUM:-chromium}"

# Always the current sources: a build left by an earlier run would show an older panel.
(cd "${REPOSITORY}/control" && vp build --config vite.simulation.config.ts >/dev/null)

python3 -m http.server "${HTTP_PORT}" --bind 127.0.0.1 \
  --directory "${REPOSITORY}/control/dist-simulation" >/dev/null 2>&1 &
HTTP_PID=$!
PROFILE="$(mktemp -d)"
"${CHROMIUM}" --headless=new --no-sandbox --disable-gpu --hide-scrollbars \
  --remote-debugging-port="${DEVTOOLS_PORT}" --remote-allow-origins='*' \
  --user-data-dir="${PROFILE}" --window-size=1280,860 about:blank >/dev/null 2>&1 &
CHROMIUM_PID=$!
trap 'kill "${HTTP_PID}" "${CHROMIUM_PID}" 2>/dev/null; wait "${CHROMIUM_PID}" 2>/dev/null; rm -rf "${PROFILE}" 2>/dev/null || true' EXIT

node "${REPOSITORY}/tools/control_panel_screenshot_driver.mjs" \
  "http://127.0.0.1:${HTTP_PORT}/simulation.html" "${OUTPUT_DIRECTORY}" "${DEVTOOLS_PORT}"
