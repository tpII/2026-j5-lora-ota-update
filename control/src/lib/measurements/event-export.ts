/**
 * The export of the event journal alone (docs/measurement-exports.md): every event the panel
 * recorded and no summary. It is the export of a panel that only listened, for example the one
 * connected to a receiver of an update that another panel loaded, whose reports and whose image
 * event hold its M3.
 */
import {
  measurementExportOf,
  type ExportLayoutOf,
  type ExportedEvent,
  type MeasurementDescription,
  type MeasurementExport,
  type ParticipatingNode,
} from "./measurement-export.ts";

export const EVENT_EXPORT_LAYOUT: ExportLayoutOf<[]> = {
  test: "events",
  role: null,
  metadata: "con las órdenes load_image y activate del panel",
  events: "todos los eventos del registro",
  tables: [],
};

/**
 * The export of every event of the journal. `commands` are the `load_image` and `activate`
 * commands the panel sent, as the export of the updates writes them in metadata.json.
 */
export function buildEventExport(
  description: MeasurementDescription,
  nodes: readonly ParticipatingNode[],
  events: Iterable<ExportedEvent>,
  commands: readonly object[],
): MeasurementExport {
  return measurementExportOf(EVENT_EXPORT_LAYOUT, {
    description,
    nodes,
    metadata: { commands },
    events,
    rows: [],
  });
}
