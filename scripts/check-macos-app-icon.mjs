#!/usr/bin/env node
/**
 * Guard the macOS app icon lookup used by Spotlight and Raycast.
 *
 * Switchy ships Contents/Resources/AppIcon.icns and does not compile an
 * Assets.car catalog. CFBundleIconName without Assets.car makes macOS 26
 * LaunchServices treat the bundle as asset-catalog based, so the icon
 * lookup fails and falls back to a generic placeholder.
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const errors = [];

function fail(message) {
  errors.push(message);
}

function read(relPath) {
  return fs.readFileSync(path.join(root, relPath), "utf8");
}

function plistString(plist, key) {
  const match = plist.match(
    new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`),
  );
  return match ? match[1] : null;
}

function hasPlistKey(plist, key) {
  return new RegExp(`<key>${key}</key>`).test(plist);
}

function assetsCarCandidates(plistRelPath) {
  const dir = path.dirname(plistRelPath);
  return [
    path.join(dir, "Assets.car"),
    path.join(dir, "Resources", "Assets.car"),
    path.join(dir, "..", "Resources", "Assets.car"),
    path.join(dir, "..", "Contents", "Resources", "Assets.car"),
  ];
}

function hasAssetsCar(plistRelPath) {
  return assetsCarCandidates(plistRelPath).some((candidate) =>
    fs.existsSync(path.join(root, candidate)),
  );
}

const tracked = execFileSync(
  "git",
  ["ls-files", "--cached", "--others", "--exclude-standard", "-z"],
  { cwd: root, encoding: "utf8" },
)
  .split("\0")
  .filter(Boolean);

const plists = tracked.filter(
  (file) => file.endsWith("Info.plist") && !file.startsWith(".design/"),
);

if (plists.length === 0) {
  fail("No Info.plist files found.");
}

for (const plistRelPath of plists) {
  const plist = read(plistRelPath);
  if (hasPlistKey(plist, "CFBundleIconName") && !hasAssetsCar(plistRelPath)) {
    fail(
      `${plistRelPath} sets CFBundleIconName without an Assets.car asset catalog.`,
    );
  }
}

const appPlistPath = "macos-app/Resources/Info.plist";
if (!fs.existsSync(path.join(root, appPlistPath))) {
  fail(`${appPlistPath} is missing.`);
} else {
  const plist = read(appPlistPath);
  if (plistString(plist, "CFBundleIconFile") !== "AppIcon") {
    fail(`${appPlistPath} must set CFBundleIconFile to AppIcon.`);
  }
  if (hasPlistKey(plist, "CFBundleIconName") && !hasAssetsCar(appPlistPath)) {
    fail(
      `${appPlistPath} must omit CFBundleIconName unless the app bundles Assets.car.`,
    );
  }
}

const buildScript = read("scripts/build-macos.sh");
if (!buildScript.includes('Contents/Resources/AppIcon.icns')) {
  fail("scripts/build-macos.sh must copy AppIcon.icns into the app bundle.");
}
if (
  /CFBundleIconName/.test(buildScript) &&
  !fs.existsSync(path.join(root, "macos-app/Resources/Assets.car"))
) {
  fail(
    "scripts/build-macos.sh mentions CFBundleIconName without a bundled Assets.car.",
  );
}

const installScript = read("scripts/install-macos.sh");
const unregisterBuildCopy =
  /"\$LSREGISTER"\s+-u\s+"\$ROOT\/macos-app\/Switchy\.app"/;
const registerInstalledApp = /"\$LSREGISTER"\s+-f\s+"\$APP_DST"/;
const unregisterIndex = installScript.search(unregisterBuildCopy);
const registerIndex = installScript.search(registerInstalledApp);
if (unregisterIndex === -1) {
  fail(
    "scripts/install-macos.sh must unregister the intermediate build copy with lsregister -u.",
  );
}
if (registerIndex === -1) {
  fail(
    "scripts/install-macos.sh must register the installed app with lsregister -f.",
  );
}
if (unregisterIndex !== -1 && registerIndex !== -1 && unregisterIndex > registerIndex) {
  fail(
    "scripts/install-macos.sh must unregister the build copy before registering the installed app.",
  );
}

if (errors.length > 0) {
  for (const error of errors) {
    console.error(error);
  }
  process.exit(1);
}

console.log("macOS app icon: passed.");
