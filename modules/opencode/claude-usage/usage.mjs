// Claude plan usage for the OpenCode sidebar. Reads Claude Code's OAuth login
// read-only and never refreshes it: refreshing rotates the refresh token and
// could sign Claude Code out. The usage endpoint is the one `/usage` uses and
// is undocumented, so every unexpected shape degrades to null/"error".
import { homedir } from "node:os";
import { open } from "node:fs/promises";
import { constants } from "node:fs";
import { isAbsolute, join } from "node:path";

const usageURL = "https://api.anthropic.com/api/oauth/usage";
const maxCredentialBytes = 64 * 1024;
const timestampPattern = /^(\d{4}-\d\d-\d\d)T\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/;

export function credentialsPath(env = process.env, home = homedir()) {
  const dir = env.CLAUDE_CONFIG_DIR;
  return join(dir && isAbsolute(dir) ? dir : join(home, ".claude"), ".credentials.json");
}

export async function readCredentials(path) {
  let file;
  try {
    file = await open(path, constants.O_RDONLY | constants.O_NONBLOCK);
    const stat = await file.stat();
    if (!stat.isFile() || stat.size > maxCredentialBytes) return null;
    const oauth = JSON.parse(await file.readFile("utf8"))?.claudeAiOauth;
    const token = oauth?.accessToken;
    if (typeof token !== "string" || !token) return null;
    return {
      token,
      expiresAt: Number.isFinite(oauth.expiresAt) ? oauth.expiresAt : null,
      plan: typeof oauth.subscriptionType === "string" && oauth.subscriptionType ? oauth.subscriptionType : null,
    };
  } catch {
    return null;
  } finally {
    await file?.close().catch(() => {});
  }
}

function parseReset(value) {
  if (typeof value !== "string") return null;
  const match = timestampPattern.exec(value);
  if (!match) return null;
  const day = new Date(`${match[1]}T00:00:00Z`);
  if (!Number.isFinite(day.getTime()) || day.toISOString().slice(0, 10) !== match[1]) return null;
  const time = Date.parse(value);
  return Number.isFinite(time) ? time : null;
}

const validPercent = (value) => typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 100;
const matches = (limit, pattern) => [limit.group, limit.kind].some((v) => typeof v === "string" && pattern.test(v));

function fromLimit(limit) {
  if (!limit || typeof limit !== "object") return null;
  const usedPercent = validPercent(limit.percent_precise) ? limit.percent_precise : limit.percent;
  if (!validPercent(usedPercent)) return null;
  const fiveHour = matches(limit, /^(five_hour|session)/);
  // Unknown kinds (monthly, overage, ...) are dropped rather than mislabelled.
  if (!fiveHour && !matches(limit, /^(weekly|seven_day)/)) return null;
  const model = limit.scope?.model?.display_name;
  const base = fiveHour ? "5h" : "weekly";
  return {
    order: fiveHour ? 0 : 1,
    window: {
      label: typeof model === "string" && model ? `${base} · ${model}` : base,
      usedPercent,
      resetsAt: parseReset(limit.resets_at),
    },
  };
}

function fromLegacy(value, label) {
  if (!value || !validPercent(value.utilization)) return null;
  return { label, usedPercent: value.utilization, resetsAt: parseReset(value.resets_at) };
}

export function parseUsage(raw) {
  let data;
  try {
    data = JSON.parse(raw);
  } catch {
    return null;
  }
  if (!data || typeof data !== "object") return null;
  let windows = [];
  if (Array.isArray(data.limits)) {
    windows = data.limits.map(fromLimit).filter(Boolean)
      .sort((a, b) => a.order - b.order).map((entry) => entry.window);
  }
  if (windows.length === 0) {
    windows = [fromLegacy(data.five_hour, "5h"), fromLegacy(data.seven_day, "weekly")].filter(Boolean);
  }
  return windows.length ? { windows } : null;
}

export async function fetchUsage(token, signal, fetchImpl = fetch) {
  try {
    const response = await fetchImpl(usageURL, {
      headers: {
        Accept: "application/json",
        Authorization: `Bearer ${token}`,
        "anthropic-beta": "oauth-2025-04-20",
      },
      // Never follow a redirect with the bearer token attached.
      redirect: "error",
      signal: AbortSignal.any([signal, AbortSignal.timeout(10_000)]),
    });
    if (response.status === 401 || response.status === 403) return { status: "auth" };
    if (!response.ok) return { status: "error" };
    const usage = parseUsage(await response.text());
    return usage ? { status: "ok", usage } : { status: "error" };
  } catch {
    return { status: "error" };
  }
}

export function visibleUsage(last, now) {
  if (!last) return null;
  if (!last.cached) return last.usage;
  const windows = last.usage.windows.filter((w) => w.resetsAt !== null && w.resetsAt > now);
  return windows.length ? { windows } : null;
}

const percentFormat = new Intl.NumberFormat("en-US", { maximumFractionDigits: 1 });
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

export function formatWindow(window, now) {
  const used = window.usedPercent;
  const filled = used > 0 ? Math.max(1, Math.round(used * 12 / 100)) : 0;
  return {
    label: window.label,
    bar: `[${"█".repeat(filled)}${"░".repeat(12 - filled)}]`,
    percent: `${percentFormat.format(used)}% used`,
    reset: window.resetsAt === null ? "" : resetLabel(window.resetsAt, now),
    tone: used >= 90 ? "error" : used >= 70 ? "warning" : "success",
  };
}
