import { execFile } from "node:child_process";
import { constants } from "node:fs";
import { open } from "node:fs/promises";
import { homedir } from "node:os";
import { isAbsolute, join } from "node:path";
import { parseReset } from "./reset.mjs";

const workspacePattern = /^[a-z0-9][a-z0-9_-]{0,127}$/i;
const creditPattern = /^(?:0|[1-9]\d{0,29})$/;

export function isWorkspaceID(value) {
  return typeof value === "string" && value === value.trim() && workspacePattern.test(value);
}

export function parseSnapshot(raw, workspaceID) {
  if (!isWorkspaceID(workspaceID)) return null;
  let data;
  try {
    data = JSON.parse(raw);
  } catch {
    return null;
  }
  if (data?.workspaceId !== workspaceID || data.schemaVersion !== 1 || data.billingScopeVersion !== 2 ||
    !["plus", "team_plus"].includes(data.billing?.planId) || !Array.isArray(data.designPlanWindows)) return null;
  const windows = data.designPlanWindows.filter((window) => window?.kind === "7d");
  if (windows.length !== 1) return null;
  const { remainingCredits, limitCredits, resetsAt } = windows[0];
  const validCredits = (value) => typeof value === "string" && value === value.trim() && creditPattern.test(value);
  if (!validCredits(remainingCredits) || !validCredits(limitCredits)) return null;
  const remaining = BigInt(remainingCredits);
  const limit = BigInt(limitCredits);
  if (limit === 0n || remaining > limit) return null;
  return {
    remainingPercent: Number((remaining * 1_000_000n + limit / 2n) / limit) / 10_000,
    resetsAt: parseReset(resetsAt),
  };
}

export function readQuota(velaPath, workspaceID, signal) {
  if (!isWorkspaceID(workspaceID) || signal.aborted) return Promise.resolve(null);
  return new Promise((resolve) => {
    execFile(velaPath, ["billing", "workspace-snapshot", "--workspace-id", workspaceID, "--format", "json"], {
      timeout: 10_000,
      maxBuffer: 256 * 1024,
      killSignal: "SIGKILL",
      signal,
    }, (error, stdout) => {
      resolve(error || signal.aborted ? null : parseSnapshot(stdout, workspaceID));
    });
  });
}

export function visibleQuota(state, workspaceID, now) {
  if (!state || state.workspaceID !== workspaceID) return null;
  if (state.quota.resetsAt !== null && state.quota.resetsAt <= now) return null;
  if (state.cached && state.quota.resetsAt === null) return null;
  return state.quota;
}

export function quotaWindow(quota) {
  return { label: "weekly", usedPercent: 100 - quota.remainingPercent, resetsAt: quota.resetsAt };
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

export function openDesignReader(velaPath) {
  let last;
  return async (signal) => {
    const workspaceID = await workspace();
    if (last?.workspaceID !== workspaceID) last = undefined;
    if (!workspaceID) return { status: "hidden" };
    const quota = await readQuota(velaPath, workspaceID, signal);
    if (workspaceID !== await workspace() || signal.aborted) return { status: "hidden" };
    if (quota) last = { workspaceID, quota };
    const cached = !quota;
    const visible = last && visibleQuota({ ...last, cached }, workspaceID, Date.now());
    if (!visible) return { status: "unavailable" };
    return { status: "ready", plan: "Go Plus", windows: [quotaWindow(visible)], cached };
  };
}
