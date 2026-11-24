import { execFile } from "node:child_process";

const workspacePattern = /^[a-z0-9][a-z0-9_-]{0,127}$/i;
const creditPattern = /^(?:0|[1-9]\d{0,29})$/;
const timestampPattern = /^(\d{4}-\d\d-\d\d)T\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/;

export function isWorkspaceID(value) {
  return typeof value === "string" && value === value.trim() && workspacePattern.test(value);
}

function parseReset(value) {
  if (typeof value !== "string" || value !== value.trim()) return null;
  const match = timestampPattern.exec(value);
  if (!match) return null;
  const day = new Date(`${match[1]}T00:00:00Z`);
  const time = Date.parse(value);
  if (!Number.isFinite(day.getTime()) || day.toISOString().slice(0, 10) !== match[1]) return null;
  return Number.isFinite(time) ? time : null;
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

const percentFormat = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
const timeFormat = new Intl.DateTimeFormat("en-US", {
  month: "short", day: "numeric", hour: "2-digit", minute: "2-digit", hourCycle: "h23",
});

function resetLabel(reset, now) {
  const minutes = Math.max(0, Math.ceil((reset - now) / 60_000));
  const days = Math.floor(minutes / 1440);
  const hours = Math.floor(minutes / 60) % 24;
  const duration = days ? `${days}d ${hours}h` : hours ? `${hours}h ${minutes % 60}m` : `${minutes}m`;
  return ` · ${duration} ${timeFormat.format(reset).replace(/, /g, " ")}`;
}

export function formatQuota(quota, now) {
  const used = 100 - quota.remainingPercent;
  const filled = used > 0 ? Math.max(1, Math.round(used * 12 / 100)) : 0;
  return {
    bar: `[${"█".repeat(filled)}${"░".repeat(12 - filled)}]`,
    label: `${percentFormat.format(quota.remainingPercent)}% left`,
    reset: quota.resetsAt === null ? "" : resetLabel(quota.resetsAt, now),
    tone: used >= 90 ? "error" : used >= 70 ? "warning" : "success",
  };
}
