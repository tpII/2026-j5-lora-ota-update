import { describe, expect, it } from "vite-plus/test";
import {
  buildActivateCommand,
  buildEchoCommand,
  buildFragmentSizeCommand,
  buildLoadImageCommand,
  buildLoadRegistersCommand,
  buildPresenceOffCommand,
  buildRadioSetCommand,
  buildRunCommand,
  buildStatusRequestCommand,
  formatFrequencyArgument,
  STATUS_REQUEST_COMMAND,
  type CommandResult,
} from "./console-command.ts";
import type { RadioSettingChanges } from "$lib/radio/radio-settings.ts";
import { assembleImage, encodeImageHeader } from "$lib/image/image-format.ts";
import { parseHex } from "$lib/utils/hex.ts";
import {
  CONSOLE_LINE_CAPACITY,
  IMAGE_LINE_CAPACITY,
  IMAGE_SIGNATURE_SIZE,
  MAXIMUM_IMAGE_SIZE,
  MAXIMUM_IMAGE_VERSION,
  MAXIMUM_ROUTE_LENGTH,
  PROGRAM_CAPACITY,
} from "$lib/protocol/protocol-contract.ts";
import signedImageVector from "../../../../firmware/protocol/test-vectors/signed-image.json";

function commandOf(result: CommandResult): string {
  if (!result.valid) {
    throw new Error(
      `invalid command: ${result.problems.map((problem) => problem.field).join(", ")}`,
    );
  }
  return result.command;
}

function problemFieldsOf(result: CommandResult): string[] {
  return result.valid ? [] : result.problems.map((problem) => problem.field);
}

describe("buildRadioSetCommand", () => {
  it("writes several pairs at once, in the documented key order", () => {
    const result = buildRadioSetCommand({ bw: 500, sf: 9, freq: 915.9, cr: 5 }, "V2");
    expect(commandOf(result)).toBe("radio freq 915.9 sf 9 bw 500 cr 5");
  });

  it("writes every key the contract defines", () => {
    const result = buildRadioSetCommand(
      { freq: 927.75, sf: 12, bw: 125, cr: 8, preamble: 16, sync: 52, power: 28, lna: "on" },
      "V4.3",
    );
    expect(commandOf(result)).toBe(
      "radio freq 927.75 sf 12 bw 125 cr 8 preamble 16 sync 52 power 28 lna on",
    );
  });

  it("checks the ranges of docs/protocol/radio.md", () => {
    expect(problemFieldsOf(buildRadioSetCommand({ freq: 914.99 }, null))).toEqual(["freq"]);
    expect(problemFieldsOf(buildRadioSetCommand({ freq: 928.01 }, null))).toEqual(["freq"]);
    expect(problemFieldsOf(buildRadioSetCommand({ sf: 6 }, null))).toEqual(["sf"]);
    expect(problemFieldsOf(buildRadioSetCommand({ sf: 13 }, null))).toEqual(["sf"]);
    expect(problemFieldsOf(buildRadioSetCommand({ bw: 62.5 }, null))).toEqual(["bw"]);
    expect(problemFieldsOf(buildRadioSetCommand({ cr: 4 }, null))).toEqual(["cr"]);
    expect(problemFieldsOf(buildRadioSetCommand({ preamble: 5 }, null))).toEqual(["preamble"]);
    expect(problemFieldsOf(buildRadioSetCommand({ preamble: 65536 }, null))).toEqual(["preamble"]);
    expect(problemFieldsOf(buildRadioSetCommand({ sync: 256 }, null))).toEqual(["sync"]);
    expect(problemFieldsOf(buildRadioSetCommand({ sync: -1 }, null))).toEqual(["sync"]);
    expect(commandOf(buildRadioSetCommand({ freq: 915, sync: 0, preamble: 65535 }, null))).toBe(
      "radio freq 915 preamble 65535 sync 0",
    );
  });

  it("checks the transmit power against the board model", () => {
    expect(commandOf(buildRadioSetCommand({ power: 2 }, "V2"))).toBe("radio power 2");
    expect(commandOf(buildRadioSetCommand({ power: 17 }, "V2"))).toBe("radio power 17");
    expect(commandOf(buildRadioSetCommand({ power: 20 }, "V2"))).toBe("radio power 20");
    expect(problemFieldsOf(buildRadioSetCommand({ power: 18 }, "V2"))).toEqual(["power"]);
    expect(problemFieldsOf(buildRadioSetCommand({ power: 19 }, "V2"))).toEqual(["power"]);
    expect(problemFieldsOf(buildRadioSetCommand({ power: 1 }, "V2"))).toEqual(["power"]);
    expect(problemFieldsOf(buildRadioSetCommand({ power: 21 }, "V2"))).toEqual(["power"]);
    expect(problemFieldsOf(buildRadioSetCommand({ power: 3 }, "V4.3"))).toEqual(["power"]);
    expect(commandOf(buildRadioSetCommand({ power: 4 }, "V4.3"))).toBe("radio power 4");
    expect(commandOf(buildRadioSetCommand({ power: 28 }, "V4.3"))).toBe("radio power 28");
    expect(problemFieldsOf(buildRadioSetCommand({ power: 29 }, "V4.3"))).toEqual(["power"]);
    expect(problemFieldsOf(buildRadioSetCommand({ power: 10.5 }, "V4.3"))).toEqual(["power"]);
  });

  it("accepts the LNA only on the V4.3", () => {
    expect(commandOf(buildRadioSetCommand({ lna: "bypass" }, "V4.3"))).toBe("radio lna bypass");
    expect(problemFieldsOf(buildRadioSetCommand({ lna: "on" }, "V2"))).toEqual(["lna"]);
  });

  it("reports every invalid value together", () => {
    expect(problemFieldsOf(buildRadioSetCommand({ sf: 5, bw: 100, power: 30 }, "V2"))).toEqual([
      "sf",
      "bw",
      "power",
    ]);
  });

  it("refuses a command without values", () => {
    expect(problemFieldsOf(buildRadioSetCommand({}, "V2"))).toEqual(["radio"]);
  });

  it("refuses the null or NaN of an empty form field", () => {
    const emptyFields = { freq: null, preamble: Number.NaN } as unknown as RadioSettingChanges;
    expect(problemFieldsOf(buildRadioSetCommand(emptyFields, "V2"))).toEqual(["freq", "preamble"]);
  });
});

describe("formatFrequencyArgument", () => {
  it("keeps at most three decimals and no trailing zeros", () => {
    expect(formatFrequencyArgument(915.9)).toBe("915.9");
    expect(formatFrequencyArgument(915.25)).toBe("915.25");
    expect(formatFrequencyArgument(915.1234)).toBe("915.123");
    expect(formatFrequencyArgument(920)).toBe("920");
  });
});

describe("buildEchoCommand", () => {
  it("writes the destination in uppercase and the optional size", () => {
    expect(commandOf(buildEchoCommand("5c21"))).toBe("echo 5C21");
    expect(commandOf(buildEchoCommand("5C21", 4))).toBe("echo 5C21 4");
    expect(commandOf(buildEchoCommand("5C21", 239))).toBe("echo 5C21 239");
  });

  it("refuses reserved identifiers and sizes out of range", () => {
    expect(problemFieldsOf(buildEchoCommand("FFFF"))).toEqual(["id"]);
    expect(problemFieldsOf(buildEchoCommand("0000"))).toEqual(["id"]);
    expect(problemFieldsOf(buildEchoCommand("5C2"))).toEqual(["id"]);
    expect(problemFieldsOf(buildEchoCommand("5C21", 3))).toEqual(["size"]);
    expect(problemFieldsOf(buildEchoCommand("5C21", 240))).toEqual(["size"]);
  });
});

describe("buildStatusRequestCommand", () => {
  it("writes the node and then the nodes of the route, in uppercase", () => {
    expect(STATUS_REQUEST_COMMAND).toBe("status_request");
    expect(commandOf(buildStatusRequestCommand("e720"))).toBe("status_request E720");
    expect(commandOf(buildStatusRequestCommand("E720", ["c3a1", "D6D8"]))).toBe(
      "status_request E720 C3A1 D6D8",
    );
  });

  it("refuses reserved identifiers, repeated nodes and routes that are too long", () => {
    expect(problemFieldsOf(buildStatusRequestCommand("FFFF"))).toEqual(["id"]);
    expect(problemFieldsOf(buildStatusRequestCommand("E720", ["0000"]))).toEqual(["via"]);
    expect(problemFieldsOf(buildStatusRequestCommand("E720", ["C3A1", "C3A1"]))).toEqual(["via"]);
    expect(problemFieldsOf(buildStatusRequestCommand("E720", ["E720"]))).toEqual(["via"]);
    const longRoute = Array.from({ length: MAXIMUM_ROUTE_LENGTH + 1 }, (_, index) => `00A${index}`);
    expect(problemFieldsOf(buildStatusRequestCommand("E720", longRoute))).toEqual(["via"]);
    expect(buildStatusRequestCommand("E720", longRoute.slice(1)).valid).toBe(true);
  });
});

describe("buildRunCommand", () => {
  it("writes count, size and interval", () => {
    expect(commandOf(buildRunCommand(300, 239, 0))).toBe("run 300 239 0");
    expect(commandOf(buildRunCommand(1, 8, 60000))).toBe("run 1 8 60000");
    expect(commandOf(buildRunCommand(65535, 239, 0))).toBe("run 65535 239 0");
  });

  it("checks the documented ranges", () => {
    expect(problemFieldsOf(buildRunCommand(0, 7, 60001))).toEqual(["count", "size", "interval"]);
    expect(problemFieldsOf(buildRunCommand(65536, 240, -1))).toEqual(["count", "size", "interval"]);
    expect(problemFieldsOf(buildRunCommand(10.5, 100, 0))).toEqual(["count"]);
  });
});

describe("buildPresenceOffCommand", () => {
  it("holds the HELLO messages for whole seconds from 1 to 3600", () => {
    expect(commandOf(buildPresenceOffCommand(1))).toBe("presence off 1");
    expect(commandOf(buildPresenceOffCommand(3600))).toBe("presence off 3600");
    expect(problemFieldsOf(buildPresenceOffCommand(0))).toEqual(["seconds"]);
    expect(problemFieldsOf(buildPresenceOffCommand(3601))).toEqual(["seconds"]);
    expect(problemFieldsOf(buildPresenceOffCommand(1.5))).toEqual(["seconds"]);
  });
});

describe("buildLoadRegistersCommand", () => {
  it("writes the four values in decimal", () => {
    expect(commandOf(buildLoadRegistersCommand([1, -2, 2147483647, 4294967295]))).toBe(
      "load_registers 1 -2 2147483647 4294967295",
    );
  });

  it("refuses missing, fractional and out-of-range values", () => {
    expect(problemFieldsOf(buildLoadRegistersCommand([1, 2.5, 4294967296]))).toEqual([
      "r2",
      "r3",
      "r4",
    ]);
  });
});

describe("buildLoadImageCommand", () => {
  it("writes the image in lowercase hexadecimal", () => {
    const image = parseHex(signedImageVector.image.toUpperCase());
    expect(commandOf(buildLoadImageCommand(image ?? new Uint8Array(0)))).toBe(
      `load_image ${signedImageVector.image}`,
    );
  });

  it("may exceed the limit of the other commands with a full image", () => {
    // A program of HALT instructions as long as the VM admits, with a signature the node will
    // reject but the panel cannot check.
    const image = assembleImage(
      encodeImageHeader(MAXIMUM_IMAGE_VERSION, PROGRAM_CAPACITY),
      new Uint8Array(PROGRAM_CAPACITY),
      new Uint8Array(IMAGE_SIGNATURE_SIZE),
    );
    const command = commandOf(buildLoadImageCommand(image));
    expect(command.length).toBe("load_image ".length + 2 * MAXIMUM_IMAGE_SIZE);
    expect(command.length).toBeGreaterThan(CONSOLE_LINE_CAPACITY);
    expect(command.length).toBeLessThanOrEqual(IMAGE_LINE_CAPACITY);
  });

  it("refuses an image too short, too long or malformed", () => {
    expect(problemFieldsOf(buildLoadImageCommand(new Uint8Array(73)))).toEqual(["image"]);
    expect(problemFieldsOf(buildLoadImageCommand(new Uint8Array(1098)))).toEqual(["image"]);
    const image = parseHex(signedImageVector.image) ?? new Uint8Array(0);
    image[0] = 0;
    expect(problemFieldsOf(buildLoadImageCommand(image))).toEqual(["image"]);
  });
});

describe("buildActivateCommand", () => {
  it("writes the version in decimal", () => {
    expect(commandOf(buildActivateCommand(1762300800))).toBe("activate 1762300800");
    expect(commandOf(buildActivateCommand(4294967295))).toBe("activate 4294967295");
  });

  it("refuses version 0 and values out of range", () => {
    expect(problemFieldsOf(buildActivateCommand(0))).toEqual(["version"]);
    expect(problemFieldsOf(buildActivateCommand(2 ** 32))).toEqual(["version"]);
    expect(problemFieldsOf(buildActivateCommand(1.5))).toEqual(["version"]);
  });
});

describe("buildFragmentSizeCommand", () => {
  it("queries the transfer state without an argument", () => {
    expect(commandOf(buildFragmentSizeCommand())).toBe("fragment_size");
  });

  it("sets a size from 32 to 231 bytes", () => {
    expect(commandOf(buildFragmentSizeCommand(32))).toBe("fragment_size 32");
    expect(commandOf(buildFragmentSizeCommand(231))).toBe("fragment_size 231");
    expect(problemFieldsOf(buildFragmentSizeCommand(31))).toEqual(["bytes"]);
    expect(problemFieldsOf(buildFragmentSizeCommand(232))).toEqual(["bytes"]);
  });
});
