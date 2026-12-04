// `npm run deploy`: publishes with your own settings (wrangler.mine.jsonc) if there are any.
import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
const mine = existsSync(new URL("wrangler.mine.jsonc", import.meta.url)) ? ["--config", "wrangler.mine.jsonc"] : [];
process.exit(spawnSync("npx", ["wrangler", "deploy", ...mine, ...process.argv.slice(2)], { stdio: "inherit", cwd: fileURLToPath(new URL(".", import.meta.url)) }).status ?? 1);
