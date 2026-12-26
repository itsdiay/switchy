import { readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import {
  cameraAssetName,
  keyTitles,
  micAssetName,
  smartCallAssetName,
  type AggregatedState,
} from "@calldeck/protocol";

const pluginRoot = join(dirname(fileURLToPath(import.meta.url)), "..");

export async function svgDataUrl(assetName: string): Promise<string> {
  const svg = await readFile(join(pluginRoot, "imgs", "actions", `${assetName}.svg`), "utf8");
  return `data:image/svg+xml;charset=utf8,${encodeURIComponent(svg)}`;
}

export async function micImage(snapshot: AggregatedState | null, connected: boolean): Promise<{
  image: string;
  title: string;
}> {
  if (!connected || !snapshot) {
    return { image: await svgDataUrl("mic-offline"), title: "OFFLINE" };
  }
  return {
    image: await svgDataUrl(micAssetName(snapshot.keys.mic)),
    title: keyTitles(snapshot).mic,
  };
}

export async function cameraImage(snapshot: AggregatedState | null, connected: boolean): Promise<{
  image: string;
  title: string;
}> {
  if (!connected || !snapshot) {
    return { image: await svgDataUrl("camera-offline"), title: "OFFLINE" };
  }
  return {
    image: await svgDataUrl(cameraAssetName(snapshot.keys.camera)),
    title: keyTitles(snapshot).camera,
  };
}

export async function smartCallImage(snapshot: AggregatedState | null, connected: boolean): Promise<{
  image: string;
  title: string;
}> {
  if (!connected || !snapshot) {
    return { image: await svgDataUrl("call-offline"), title: "OFFLINE" };
  }
  return {
    image: await svgDataUrl(smartCallAssetName(snapshot.keys.smartCall)),
    title: keyTitles(snapshot).smartCall,
  };
}
