import { DEFAULT_HOST, DEFAULT_PORT } from "@calldeck/protocol";

async function main(): Promise<void> {
  const command = process.argv[2] ?? "status";
  const port = Number(process.env.CALLDECK_PORT ?? DEFAULT_PORT);
  const base = `http://${DEFAULT_HOST}:${port}`;

  if (command === "health") {
    const response = await fetch(`${base}/health`);
    console.log(await response.text());
    return;
  }

  const response = await fetch(`${base}/v1/snapshot`);
  if (!response.ok) {
    throw new Error(`CallDeck daemon is not reachable on ${base}`);
  }
  console.log(JSON.stringify(await response.json(), null, 2));
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : error);
  process.exit(1);
});
