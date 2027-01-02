// Print the usage windows of every plan as JSON. See README.md for the format.
import { readFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import { workspace } from "./models.mjs";
import { readUsage } from "./usage.mjs";

if (process.argv.length > 2) {
  console.error("Usage: plan-usage");
  process.exit(2);
}
const file = join(process.env.PI_CODING_AGENT_DIR || join(homedir(), ".pi/agent"), "auth.json");
let logins;
try {
  logins = JSON.parse(await readFile(file, "utf8"));
} catch (error) {
  // JSON errors quote the file, which holds keys.
  if (error.code !== "ENOENT") {
    console.error("plan-usage: cannot read Pi's auth.json");
    process.exit(1);
  }
  logins = {};
}
console.log(JSON.stringify(await readUsage(logins, await workspace()), null, 2));
