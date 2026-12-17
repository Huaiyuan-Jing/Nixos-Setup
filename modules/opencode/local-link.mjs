import { execFile } from "node:child_process";
import { stat } from "node:fs/promises";
import { homedir } from "node:os";
import { resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { promisify } from "node:util";

const run = promisify(execFile);

export async function openLink(href, directory, openUrl) {
  if (/^https?:/i.test(href)) return openUrl(href);
  if (href.startsWith("//") || href.startsWith("#")) throw new Error(`Unsupported link: ${href}`);

  const base = pathToFileURL(resolve(directory ?? process.cwd()) + "/");
  const url = href.startsWith("~/")
    ? new URL(href.slice(2), pathToFileURL(homedir() + "/"))
    : new URL(href, base);
  if (url.protocol !== "file:" || url.host) throw new Error(`Unsupported link: ${href}`);

  const path = fileURLToPath(url);
  const info = await stat(path);
  if (!info.isFile() && !info.isDirectory()) throw new Error(`Unsupported file: ${path}`);
  // Let the desktop choose by MIME type. Never evaluate link text as a command.
  await run("gio", ["open", path]);
}
