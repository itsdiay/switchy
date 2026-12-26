import { randomBytes } from "node:crypto";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { appSupportDir, tokenPath } from "./paths";

export async function loadOrCreateToken(): Promise<string> {
  await mkdir(appSupportDir(), { recursive: true, mode: 0o700 });
  try {
    const existing = (await readFile(tokenPath(), "utf8")).trim();
    if (existing.length >= 16) return existing;
  } catch {
    // Create a new token below.
  }
  const token = randomBytes(24).toString("hex");
  await writeFile(tokenPath(), `${token}\n`, { encoding: "utf8", mode: 0o600 });
  return token;
}
