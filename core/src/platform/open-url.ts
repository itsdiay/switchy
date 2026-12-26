import { spawn } from "node:child_process";
import type { MeetingProvider } from "@switchy/protocol";

export interface OpenUrlOptions {
  browserApp: string;
  provider: MeetingProvider | string;
  macApps?: string[];
}

const NATIVE_PROVIDERS = new Set([
  "facetime",
  "slack",
  "zoom",
  "discord",
  "teams",
  "whatsapp",
  "telegram",
]);

const NATIVE_SCHEMES = [
  "facetime",
  "facetime-audio:",
  "slack:",
  "zoommtg:",
  "zoomus:",
  "discord:",
  "msteams:",
  "whatsapp:",
  "tg:",
];

function run(command: string, args: string[]): Promise<void> {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { stdio: "ignore" });
    child.on("error", reject);
    child.on("exit", (code) => {
      if (code === 0) resolve();
      else reject(new Error(`${command} ${args.join(" ")} exited with ${code}`));
    });
  });
}

async function tryOpen(command: string, args: string[]): Promise<boolean> {
  try {
    await run(command, args);
    return true;
  } catch {
    return false;
  }
}

function isNativeLaunch(url: string, provider: string): boolean {
  if (NATIVE_PROVIDERS.has(provider)) return true;
  return NATIVE_SCHEMES.some((scheme) => url.startsWith(scheme));
}

export async function openUrl(url: string, options: OpenUrlOptions): Promise<void> {
  if (process.platform !== "darwin") {
    return;
  }

  if (isNativeLaunch(url, String(options.provider))) {
    if (await tryOpen("open", [url])) return;
    for (const app of options.macApps ?? []) {
      if (await tryOpen("open", ["-a", app])) return;
    }
    if (options.provider === "slack" && (await tryOpen("open", ["-a", "Slack", url]))) return;
  }

  const browsers = [options.browserApp, "Dia", "Dia Browser"].filter(
    (name, index, all) => name && all.indexOf(name) === index,
  );
  for (const browser of browsers) {
    if (await tryOpen("open", ["-a", browser, url])) return;
  }

  await run("open", [url]);
}
