import { createHash } from "node:crypto";

const valid = n => Number.isFinite(n) && n >= 0;
const limit = (label, usedPercent, resetsAt, estimated = false) => ({
  label, usedPercent, resetsAt: Number.isSafeInteger(resetsAt) && resetsAt > 0 ? resetsAt : null, estimated,
});

async function commandCode(get) {
  const root = "https://api.commandcode.ai/alpha";
  const identity = await get(`${root}/whoami?limits=1`);
  const scope = identity?.data ?? identity;
  const org = scope?.org ?? scope?.organization;
  const id = org ? org.id : scope?.user?.id;
  if (typeof id !== "string" || !id) throw new Error("Unknown Command Code account");
  const query = org ? `?orgId=${encodeURIComponent(id)}` : "";
  const [bill, summary] = await Promise.all([
    get(`${root}/billing/credits${query}`),
    get(`${root}/usage/summary${query}`).catch(error => {
      if (error.login) throw error;
    }),
  ]);
  const windows = [];
  for (const [key, label] of [["fiveHour", "5h"], ["weekly", "weekly"]]) {
    const { used, cap, resetAt } = bill?.windowLimits?.[key] ?? {};
    if (valid(used) && valid(cap) && cap > 0) windows.push(limit(label, Math.min(100, used / cap * 100), resetAt));
  }
  // The API has no monthly cap. Estimate it from what was spent and what the plan has left.
  const spent = summary?.totalCredits ?? summary?.totalCost;
  const left = bill?.credits?.monthlyCredits;
  if (valid(spent) && valid(left) && spent + left > 0) {
    windows.push(limit("monthly", spent / (spent + left) * 100, null, true));
  }
  return windows;
}

async function openCodeGo(get) {
  const { usage } = await get("https://opencode.ai/zen/go/v1/usage");
  return ["rolling", "weekly", "monthly"].flatMap(label => {
    const { percent, resetsAt } = usage?.[label] ?? {};
    // Without a time zone the reset time would be a guess.
    const reset = /T.*(Z|[+-]\d\d:\d\d)$/.test(resetsAt) ? Date.parse(resetsAt) : resetsAt;
    return valid(percent) && percent <= 100 ? [limit(label, percent, reset)] : [];
  });
}

// OpenDesign quotas come from `vela billing`.
const readers = { commandcode: commandCode, "opencode-go": openCodeGo, opendesign: null };

// Read every plan. One failing service never hides the others.
export async function readUsage(logins, workspace, request = fetch) {
  const entries = Object.entries(readers).map(async ([provider, read]) => {
    const key = logins[provider]?.type === "api_key" ? logins[provider].key : "";
    const reading = {
      status: "login", readAt: Date.now(), cached: false, windows: [],
      // Changes with the login; the key cannot be recovered from it.
      connection: key ? createHash("sha256").update(`${provider}:${key}`).digest("hex").slice(0, 24) : null,
      ...provider === "opendesign" && { workspace: workspace || null },
    };
    const signal = AbortSignal.timeout(10_000);
    const get = async url => {
      const response = await request(url, {
        headers: { Accept: "application/json", Authorization: `Bearer ${key}` }, redirect: "error", signal,
      });
      if (!response.ok) {
        throw Object.assign(new Error("Request failed"), { login: [401, 403].includes(response.status) });
      }
      return response.json();
    };
    if (key && !read) reading.status = "unsupported";
    else if (key) {
      try {
        reading.windows = await read(get);
        reading.status = reading.windows.length ? "ready" : "unavailable";
      } catch (error) {
        reading.status = error.login ? "login" : "unavailable";
      }
    }
    return [provider, reading];
  });
  return Object.fromEntries(await Promise.all(entries));
}
