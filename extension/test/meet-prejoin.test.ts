import { describe, expect, it } from "vitest";
import { adapterInCall, adapterInLobby } from "../src/adapters";
import { isInCall, isMeetPrejoin, queryJoinButton } from "../src/selectors";

interface FakeElement {
  tag: string;
  attrs: Record<string, string>;
  text: string;
  children: FakeElement[];
}

function el(tag: string, attrs: Record<string, string> = {}, text = "", children: FakeElement[] = []): FakeElement {
  return { tag, attrs, text, children };
}

function descendants(node: FakeElement): FakeElement[] {
  return node.children.flatMap((child) => [child, ...descendants(child)]);
}

function textOf(node: FakeElement): string {
  return [node.text, ...node.children.map(textOf)].join(" ");
}

function wrap(node: FakeElement): HTMLElement {
  return {
    getAttribute: (name: string) => node.attrs[name] ?? null,
    get textContent() {
      return textOf(node);
    },
  } as unknown as HTMLElement;
}

function matches(node: FakeElement, selector: string): boolean {
  const attr = selector.match(/^([a-z]*)((?:\[[^\]]+\])*)$/i);
  if (!attr) return false;
  const [, tag, filters] = attr;
  if (tag && node.tag !== tag.toLowerCase()) return false;
  for (const [, name, op, value] of filters.matchAll(/\[([\w-]+)(?:(\*?=)"([^"]*)"(?: i)?)?\]/g)) {
    const actual = node.attrs[name];
    if (actual === undefined) return false;
    if (op === "=" && actual !== value) return false;
    if (op === "*=" && !actual.toLowerCase().includes(value.toLowerCase())) return false;
  }
  return true;
}

function fakeDocument(children: FakeElement[]): ParentNode {
  const body = el("body", {}, "", children);
  const all = descendants(body);
  return {
    body: wrap(body),
    querySelector: (selector: string) => {
      const found = all.find((node) => selector.split(",").some((part) => matches(node, part.trim())));
      return found ? wrap(found) : null;
    },
    querySelectorAll: (selector: string) => {
      const parts = selector.split(",").map((part) => part.trim());
      return all.filter((node) => parts.some((part) => matches(node, part.replace(/\[role='button'\]/, "[role=\"button\"]")))).map(wrap);
    },
  } as unknown as ParentNode;
}

const mic = (muted: boolean) =>
  el("button", { "data-is-muted": String(muted), "aria-label": muted ? "Turn on microphone" : "Turn off microphone" });
const camera = (off: boolean) =>
  el("button", { "data-is-muted": String(off), "aria-label": off ? "Turn on camera" : "Turn off camera" });
const leave = () => el("button", { "aria-label": "Leave call" });

describe("Google Meet pre-join detection", () => {
  it("does not treat the pre-join lobby as a call", () => {
    const lobby = fakeDocument([
      el("div", {}, "Camera is off", [mic(true), camera(true)]),
      el("button", {}, "Join now"),
      el("button", {}, "Other ways to join"),
    ]);
    expect(isMeetPrejoin(lobby)).toBe(true);
    expect(isInCall(lobby)).toBe(false);
    expect(adapterInCall("meet", lobby)).toBe(false);
  });

  it("does not treat an Ask to join lobby as a call", () => {
    const lobby = fakeDocument([mic(false), camera(true), el("button", { "aria-label": "Ask to join" }, "Ask to join")]);
    expect(adapterInCall("meet", lobby)).toBe(false);
  });

  it("tells the lobby from a call and from an ended one", () => {
    expect(adapterInLobby("meet", fakeDocument([mic(true), camera(true), el("button", {}, "Join now")]))).toBe(true);
    expect(adapterInLobby("meet", fakeDocument([mic(false), camera(false), leave()]))).toBe(false);
    expect(adapterInLobby("meet", fakeDocument([el("button", {}, "Rejoin")]))).toBe(false);
  });

  it.each(["zoom", "teams"] as const)("treats the %s screen before joining as a lobby, not a call", (app) => {
    const controls = [el("button", { "aria-label": "Mute" }), el("button", { "aria-label": "Turn camera off" })];
    const lobby = fakeDocument([...controls, el("button", {}, "Join now")]);
    expect(adapterInCall(app, lobby)).toBe(false);
    expect(adapterInLobby(app, lobby)).toBe(true);
    const call = fakeDocument([...controls, el("button", {}, "Join now"), el("button", { "aria-label": "Leave" })]);
    expect(adapterInCall(app, call)).toBe(true);
    expect(adapterInLobby(app, call)).toBe(false);
    expect(adapterInLobby(app, fakeDocument([el("button", {}, "Join")]))).toBe(false);
  });

  it("does not treat the waiting room as a call", () => {
    const waiting = fakeDocument([
      el("div", {}, "Asking to be let in..."),
      el("div", {}, "You'll join the call when someone lets you in"),
      mic(true),
      camera(true),
    ]);
    expect(isMeetPrejoin(waiting)).toBe(true);
    expect(adapterInCall("meet", waiting)).toBe(false);
  });

  it("does not treat a lobby with only preview mic and camera buttons as a call", () => {
    const lobby = fakeDocument([el("div", {}, "Camera is off"), mic(true), camera(true)]);
    expect(adapterInCall("meet", lobby)).toBe(false);
  });

  it("finds the lobby join button and ignores Other ways to join", () => {
    const joinNow = fakeDocument([
      mic(true),
      camera(true),
      el("button", {}, "Other ways to join"),
      el("button", {}, "Join now"),
    ]);
    expect(queryJoinButton(joinNow)?.textContent).toContain("Join now");

    const ask = fakeDocument([el("button", { "aria-label": "Ask to join" }, "Ask to join")]);
    expect(queryJoinButton(ask)?.getAttribute("aria-label")).toBe("Ask to join");

    const switched = fakeDocument([el("button", {}, "Switch here")]);
    expect(queryJoinButton(switched)?.textContent).toContain("Switch here");

    const zoom = fakeDocument([el("button", {}, "Join")]);
    expect(queryJoinButton(zoom)?.textContent).toBe("Join");
  });

  it("treats the meeting as a call once the Leave call button is present", () => {
    const call = fakeDocument([mic(false), camera(false), leave(), el("div", {}, "Reha Team")]);
    expect(isMeetPrejoin(call)).toBe(false);
    expect(isInCall(call)).toBe(true);
    expect(adapterInCall("meet", call)).toBe(true);
  });
});
