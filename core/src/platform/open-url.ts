import { spawn } from "node:child_process";
import type { MeetingProvider } from "@calldeck/protocol";

export interface OpenUrlOptions {
  browserApp: string;
  provider: MeetingProvider | string;
}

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

export async function openUrl(url: string, options: OpenUrlOptions): Promise<void> {
  if (process.platform !== "darwin") {
    return;
  }

  if (options.provider === "facetime" || url.startsWith("facetime")) {
    if (await tryOpen("open", [url])) return;
  }

  if (options.provider === "slack" || url.startsWith("slack:")) {
    if (await tryOpen("open", ["-a", "Slack", url])) return;
    if (await tryOpen("open", [url])) return;
  }

  const browsers = [options.browserApp, "Dia", "Dia Browser"].filter(
    (name, index, all) => name && all.indexOf(name) === index,
  );
  for (const browser of browsers) {
    if (await tryOpen("open", ["-a", browser, url])) return;
  }

  await run("open", [url]);
}
