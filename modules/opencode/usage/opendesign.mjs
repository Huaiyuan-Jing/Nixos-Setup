import { constants } from "node:fs";
import { open } from "node:fs/promises";
import { homedir } from "node:os";
import { isAbsolute, join } from "node:path";

const workspacePattern = /^[a-z0-9][a-z0-9_-]{0,127}$/i;

export function isWorkspaceID(value) {
  return typeof value === "string" && value === value.trim() && workspacePattern.test(value);
}

export async function workspace() {
  const xdg = process.env.XDG_CONFIG_HOME;
  const path = join(xdg && isAbsolute(xdg) ? xdg : join(homedir(), ".config"), "opencode", "opendesign-workspace");
  let file;
  try {
    file = await open(path, constants.O_RDONLY | constants.O_NONBLOCK);
    const stat = await file.stat();
    if (!stat.isFile() || stat.size > 256) return "";
    const buffer = Buffer.alloc(257);
    const { bytesRead } = await file.read(buffer, 0, buffer.length, 0);
    const id = buffer.toString("utf8", 0, bytesRead).trim();
    return bytesRead <= 256 && isWorkspaceID(id) ? id : "";
  } catch {
    return "";
  } finally {
    await file?.close().catch(() => {});
  }
}
