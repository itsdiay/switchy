import { DEFAULT_PORT } from "@calldeck/protocol";
import { CallDeckBridge } from "./bridge";
import { createMicController } from "./mic/controller";
import { createNativeWatcher } from "./native/watcher";
import { loadRuntimeConfig } from "./runtime";
import { loadSettings } from "./settings";
import { loadOrCreateToken } from "./token";

async function main(): Promise<void> {
  const token = await loadOrCreateToken();
  const settings = await loadSettings();
  const runtime = await loadRuntimeConfig();
  const mic = createMicController(runtime.audioHelperPath);

  let bridge: CallDeckBridge | undefined;
  const watcher = createNativeWatcher(runtime.watcherPath, (state) => {
    bridge?.applyNativeState(state);
  });

  bridge = new CallDeckBridge({
    token,
    port: runtime.port ?? DEFAULT_PORT,
    settings,
    mic,
    watcher,
  });

  await bridge.start();
  const snapshot = bridge.getSnapshot();
  console.log(
    JSON.stringify({
      ok: true,
      service: "calldeck",
      port: runtime.port ?? DEFAULT_PORT,
      status: snapshot.status,
    }),
  );

  const shutdown = async () => {
    await bridge?.stop();
    process.exit(0);
  };
  process.on("SIGINT", () => void shutdown());
  process.on("SIGTERM", () => void shutdown());
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
