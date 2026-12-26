import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { build } from "esbuild";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import {
  CALL_APPS,
  DEFAULT_SETTINGS,
  appLabel,
  smartCallAssetName,
  type AggregatedState,
  type CallApp,
} from "@switchy/protocol";

const root = join(dirname(fileURLToPath(import.meta.url)), "../..");
const plugin = join(root, "streamdeck-plugin/com.switchy.controls.sdPlugin");
const handoff = join(root, ".design/handoff/updates/2026-12-25-03-stream-deck-plugin");

type Rendered = { image: string; title: string };
type Key = {
  image: string;
  title: string;
  isKey(): boolean;
  setImage(image: string): Promise<void>;
  setTitle(title: string): Promise<void>;
};
type Action = {
  actions: Key[];
  onWillAppear(ev: unknown): Promise<void>;
  onKeyDown(ev: unknown): Promise<void>;
};
type Harness = {
  bridge: {
    snapshot: AggregatedState | null;
    connected: boolean;
    listeners: Array<() => void>;
    commands: string[];
  };
  actions: { call: Action; mic: Action; cam: Action };
  uuids: Record<string, string>;
  render: {
    smartCallImage(s: AggregatedState | null, c: boolean): Promise<Rendered>;
    micImage(s: AggregatedState | null, c: boolean): Promise<Rendered>;
    cameraImage(s: AggregatedState | null, c: boolean): Promise<Rendered>;
  };
};

let harness: Harness;
let temp: string;
let fixtures: {
  calls: Record<string, { title?: string; caller?: string; seconds: number }>;
  nextMeeting: { title: string; startsInMinutes: number };
  incoming: { caller: string };
  settings: { calendarLookaheadMinutes: number; defaultCallApp: CallApp };
};

function snapshot(overrides: Partial<AggregatedState> = {}): AggregatedState {
  return {
    status: "idle",
    source: "system",
    appLabel: "System Mic",
    durationMs: null,
    startedAt: null,
    incoming: null,
    micMuted: false,
    cameraOff: true,
    cameraAvailable: false,
    micMode: "system",
    smartCall: "start",
    keys: { mic: "unmuted", camera: "idle", smartCall: "start" },
    health: {
      daemon: true,
      plugin: true,
      extension: true,
      accessibility: true,
      calendar: true,
      watcher: true,
    },
    settings: {
      ...DEFAULT_SETTINGS,
      calendarLookaheadMinutes: fixtures.settings.calendarLookaheadMinutes,
      defaultCallApp: fixtures.settings.defaultCallApp,
    },
    nextMeeting: null,
    detected: { apps: [], tabs: [] },
    preview: false,
    updatedAt: 0,
    ...overrides,
  };
}

function meeting(): AggregatedState {
  const startMs = fixtures.nextMeeting.startsInMinutes * 60_000;
  return snapshot({
    smartCall: "join",
    keys: { mic: "unmuted", camera: "idle", smartCall: "join" },
    nextMeeting: {
      id: "1",
      title: fixtures.nextMeeting.title,
      startMs,
      endMs: startMs + fixtures.calls.meet.seconds * 1000,
      calendar: "",
      url: "https://meet.google.com/",
      provider: "meet",
    },
  });
}

function incoming(app: CallApp, iphone = false): AggregatedState {
  return snapshot({
    status: "incoming",
    source: app,
    appLabel: appLabel(app),
    incoming: {
      app,
      label: iphone ? "iPhone Call" : appLabel(app),
      caller: fixtures.incoming.caller,
      ...(iphone ? { via: "iphone" as const } : {}),
    },
    via: iphone ? "iphone" : null,
    smartCall: "answer",
    keys: { mic: "unmuted", camera: "idle", smartCall: "answer" },
  });
}

function active(muted = false, cameraOff = false): AggregatedState {
  return snapshot({
    status: "in-call",
    source: muted ? "slack" : "meet",
    appLabel: muted ? "Slack" : "Google Meet",
    callTitle: muted ? fixtures.calls.slack.title : fixtures.calls.meet.title,
    durationMs: (muted ? fixtures.calls.slack.seconds : fixtures.calls.meet.seconds) * 1000,
    micMuted: muted,
    cameraOff,
    cameraAvailable: true,
    micMode: "call",
    smartCall: "leave",
    keys: {
      mic: muted ? "muted" : "unmuted",
      camera: cameraOff ? "off" : "on",
      smartCall: "leave",
    },
  });
}

function start(app: CallApp): AggregatedState {
  const base = snapshot();
  return { ...base, settings: { ...base.settings, defaultCallApp: app } };
}

async function show(state: AggregatedState | null, connected = true) {
  harness.bridge.snapshot = state;
  harness.bridge.connected = connected;
  const result = {} as Record<"call" | "mic" | "cam", Rendered>;
  for (const kind of ["call", "mic", "cam"] as const) {
    const action = harness.actions[kind];
    await action.onWillAppear({ action: action.actions[0] });
    result[kind] = { image: action.actions[0].image, title: action.actions[0].title };
  }
  return result;
}

async function expectKey(rendered: Rendered, name: string) {
  const prefix = "data:image/svg+xml;charset=utf8,";
  expect(rendered.image.startsWith(prefix)).toBe(true);
  const svg = decodeURIComponent(rendered.image.slice(prefix.length));
  expect(svg).toBe(await readFile(join(handoff, "assets/actions/svg", `${name}.svg`), "utf8"));
  expect(rendered.title).toBe("");
}

beforeAll(async () => {
  fixtures = JSON.parse(await readFile(join(handoff, "fixtures.json"), "utf8"));
  await mkdir(join(plugin, "bin"), { recursive: true });
  const unique = await mkdtemp(join(plugin, "bin", "test-"));
  await rm(unique, { recursive: true });
  temp = `${unique}.mjs`;
  const entry = `
    export { bridge } from "../bridge";
    export * as render from "./src/render";
    export { uuids } from "@elgato/streamdeck";
    import { SmartCallAction } from "./src/actions/smart-call";
    import { MuteMicAction } from "./src/actions/mute-mic";
    import { CameraAction } from "./src/actions/camera";
    export const actions = {
      call: new SmartCallAction(),
      mic: new MuteMicAction(),
      cam: new CameraAction(),
    };
  `;
  const mocks: Record<string, string> = {
    sdk: `
      export const uuids = {};
      export class SingletonAction {
        actions = [{
          image: "",
          title: "previous title",
          isKey() { return true; },
          async setImage(image) { this.image = image; },
          async setTitle(title) { this.title = title; },
        }];
      }
      export function action(options) {
        return (target) => { uuids[target.name] = options.UUID; };
      }
    `,
    bridge: `
      export const bridge = {
        snapshot: null,
        connected: false,
        listeners: [],
        commands: [],
        onChange(listener) { this.listeners.push(listener); },
        send(command) { this.commands.push(command); },
      };
    `,
  };
  const result = await build({
    stdin: {
      contents: entry,
      resolveDir: join(root, "streamdeck-plugin"),
      loader: "ts",
    },
    bundle: true,
    write: false,
    platform: "node",
    format: "esm",
    target: "node24",
    tsconfig: join(root, "streamdeck-plugin/tsconfig.json"),
    plugins: [{
      name: "mock-stream-deck",
      setup(builder) {
        builder.onResolve({ filter: /^@elgato\/streamdeck$/ }, () => ({ path: "sdk", namespace: "mock" }));
        builder.onResolve({ filter: /^\.\.\/bridge$/ }, () => ({ path: "bridge", namespace: "mock" }));
        builder.onLoad({ filter: /.*/, namespace: "mock" }, (args) => ({
          contents: mocks[args.path],
          loader: "js",
        }));
      },
    }],
  });
  // render.ts resolves images relative to the bundled plugin's bin directory.
  await writeFile(temp, result.outputFiles[0].text);
  harness = await import(pathToFileURL(temp).href);
});

afterAll(async () => {
  if (temp) await rm(temp, { force: true, recursive: true });
});

describe("Stream Deck key rendering", () => {
  it("renders microphone, camera, join, and leave states with empty titles", async () => {
    let out = await show(meeting());
    await expectKey(out.call, "call-join");
    await expectKey(out.mic, "mic-unmuted");
    await expectKey(out.cam, "camera-idle");

    const system = meeting();
    system.keys.mic = "system-muted";
    system.micMuted = true;
    await expectKey((await show(system)).mic, "mic-system-muted");

    out = await show(active());
    await expectKey(out.call, "call-leave");
    await expectKey(out.mic, "mic-unmuted");
    await expectKey(out.cam, "camera-on");

    out = await show(active(true, true));
    await expectKey(out.call, "call-leave");
    await expectKey(out.mic, "mic-muted");
    await expectKey(out.cam, "camera-off");
  });

  it.each(CALL_APPS)("renders answer and start keys for %s", async (app) => {
    const other = app === "zoom" ? "meet" : "zoom";
    const call = incoming(app);
    call.settings = { ...call.settings, defaultCallApp: other };
    await expectKey((await show(call)).call, `call-answer-${app}`);
    await expectKey((await show(start(app))).call, `call-start-${app}`);
  });

  it("uses FaceTime artwork for iPhone calls", async () => {
    const out = await show(incoming("facetime", true));
    await expectKey(out.call, "call-answer-facetime");
    await expectKey(out.cam, "camera-idle");
  });

  it("renders offline keys before the first snapshot and after disconnecting", async () => {
    for (const state of [null, active(true, true)]) {
      const out = await show(state, false);
      await expectKey(out.call, "call-offline");
      await expectKey(out.mic, "mic-offline");
      await expectKey(out.cam, "camera-offline");
    }
    const out = await show(null, true);
    await expectKey(out.call, "call-offline");
    await expectKey(out.mic, "mic-offline");
    await expectKey(out.cam, "camera-offline");
    await expectKey((await show(start("zoom"), true)).call, "call-start-zoom");
  });

  it("updates keys when the bridge changes and sends the existing commands", async () => {
    harness.bridge.snapshot = incoming("teams");
    harness.bridge.connected = true;
    for (const listener of harness.bridge.listeners) listener();
    const expected = await readFile(join(handoff, "assets/actions/svg/call-answer-teams.svg"), "utf8");
    await expect.poll(() => decodeURIComponent(harness.actions.call.actions[0].image)).toContain(expected);
    harness.bridge.commands.length = 0;
    for (const action of Object.values(harness.actions)) await action.onKeyDown({});
    expect(harness.bridge.commands).toEqual(["smartCall", "toggleMic", "toggleCamera"]);
  });

  it("preserves action identifiers and references the supplied plugin icons", async () => {
    const manifest = JSON.parse(await readFile(join(plugin, "manifest.json"), "utf8"));
    expect(manifest.Name).toBe("Switchy");
    expect(manifest.Category).toBe("Switchy");
    expect(manifest.UUID).toBe("com.switchy.controls");
    expect(manifest.Actions.map((a: { UUID: string }) => a.UUID)).toEqual([
      "com.switchy.controls.mute-mic",
      "com.switchy.controls.smart-call",
      "com.switchy.controls.camera",
    ]);
    expect(harness.uuids).toEqual({
      MuteMicAction: "com.switchy.controls.mute-mic",
      SmartCallAction: "com.switchy.controls.smart-call",
      CameraAction: "com.switchy.controls.camera",
    });
    expect(manifest.Icon).toBe("imgs/plugin/plugin-icon");

    const icons: Array<[string, string, number]> = [
      [manifest.Icon, "plugin-icon", 256],
      [manifest.CategoryIcon, "category-icon", 28],
      [manifest.Actions[0].Icon, "mute-mic-icon", 20],
      [manifest.Actions[1].Icon, "smart-call-icon", 20],
      [manifest.Actions[2].Icon, "camera-icon", 20],
    ];
    for (const [path, name, size] of icons) {
      // The Switchy logo changed after this handoff, so its source is assets/icons.
      const isLogo = name === "plugin-icon" || name === "category-icon";
      const source = isLogo ? join(root, "assets/icons/png") : join(handoff, "assets/plugin");
      for (const suffix of ["", "@2x"]) {
        const png = await readFile(join(plugin, `${path}${suffix}.png`));
        expect(png.equals(await readFile(join(source, `${name}${suffix}.png`)))).toBe(true);
        const expectedSize = suffix ? size * 2 : size;
        expect([png.readUInt32BE(16), png.readUInt32BE(20)]).toEqual([expectedSize, expectedSize]);
      }
    }
    for (const action of manifest.Actions) {
      // The label is part of the art, so Stream Deck must not draw its own on top.
      expect(action.UserTitleEnabled).toBe(false);
      expect(action.States[0].ShowTitle).toBe(false);
      expect(action.States[0].Title).toBe("");
      await readFile(join(plugin, `${action.States[0].Image}.png`));
    }
    expect(smartCallAssetName("answer")).toBe("call-answer-meet");
  });
});
