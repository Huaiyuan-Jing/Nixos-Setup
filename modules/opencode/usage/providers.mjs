import { readUsage as codex } from "./codex.mjs";
import { parseReset } from "./reset.mjs";

const unavailable = { status: "unavailable" };
const valid = (n) => Number.isFinite(n) && n >= 0;
const timestamp = (n) => Number.isSafeInteger(n) && n > 0 && n <= 8.64e15 ? n : null;
const ready = (windows) => windows.length ? { status: "ready", windows } : unavailable;

export function goUsage(go) {
  const windows = [];
  for (const label of ["rolling", "weekly", "monthly"]) {
    const entry = go?.[label];
    if (!valid(entry?.percent) || entry.percent > 100) continue;
    const reset = entry.resetsAt;
    const ms = typeof reset === "string" ? parseReset(reset) : reset;
    windows.push({ label, usedPercent: entry.percent, resetsAt: timestamp(ms) });
  }
  return ready(windows);
}

function deepSeek(data) {
  if (!Array.isArray(data?.balance_infos)) return unavailable;
  const balances = [];
  for (const row of data.balance_infos) {
    const amount = row?.total_balance;
    if (typeof row?.currency === "string" && /^[A-Z]{3}$/.test(row.currency) &&
        typeof amount === "string" && /^-?\d{1,16}(\.\d{1,10})?$/.test(amount)) {
      balances.push(`${row.currency} ${amount}`);
    }
  }
  return balances.length ? { status: "ready", balances } : unavailable;
}

async function commandCode(get) {
  const root = "https://api.commandcode.ai/alpha";
  const identity = await get(`${root}/whoami?limits=1`);
  const scope = identity?.data ?? identity;
  if (!scope || identity.success === false || scope.success === false) return unavailable;
  const org = scope.org ?? scope.organization;
  const id = org != null ? org.id : scope.user?.id;
  if (typeof id !== "string" || !id.trim()) return unavailable;
  const query = org != null ? `?orgId=${encodeURIComponent(id)}` : "";
  const [bill, summary] = await Promise.all([
    get(`${root}/billing/credits${query}`),
    get(`${root}/usage/summary${query}`).catch(error => {
      if (error === 401 || error === 403) throw error;
      return null;
    }),
  ]);
  const windows = [];
  for (const [key, label] of [["fiveHour", "5h"], ["weekly", "weekly"]]) {
    const entry = bill?.windowLimits?.[key];
    if (!valid(entry?.used) || !valid(entry.cap) || entry.cap === 0) continue;
    windows.push({ label, usedPercent: Math.min(100, entry.used / entry.cap * 100), resetsAt: timestamp(entry.resetAt) });
  }
  // The API has no monthly cap. Derive the share spent from the same account's
  // remaining credit pools and summary. Missing data must not look like 0%.
  const spent = summary?.totalCredits ?? summary?.totalCost;
  const balance = bill?.credits;
  const amounts = [spent, balance?.monthlyCredits, balance?.purchasedCredits, balance?.freeCredits];
  if (amounts.every(valid)) {
    const total = amounts.reduce((sum, amount) => sum + amount);
    if (total > 0 && Number.isFinite(total)) windows.push({ label: "monthly", usedPercent: spent / total * 100, resetsAt: null });
  }
  // Keep the panel's combined balance, but do not budget purchased credits.
  const reading = ready(windows);
  if (reading.status === "ready") {
    reading.subscriptionUsed = valid(spent) && valid(balance?.monthlyCredits) && balance.monthlyCredits > 0
      ? spent / (spent + balance.monthlyCredits) * 100 : null;
  }
  return reading;
}

// The RPC takes a provider ID, never a target URL or a credential.
export async function readProvider(provider, connection, signal, fetchImpl = fetch) {
  if (provider === "openai") return codex(connection, signal, fetchImpl);
  if (!["deepseek", "commandcode", "opencode-go"].includes(provider)) return unavailable;
  try {
    const active = await connection.active(provider);
    if (!active) return { status: "hidden" };
    const value = await connection.resolve(active);
    if (value?.type !== "key" || typeof value.key !== "string" || !value.key) return { status: "login" };
    const requestSignal = AbortSignal.any([signal, AbortSignal.timeout(10_000)]);
    const get = async (url) => {
      const response = await fetchImpl(url, {
        headers: { Accept: "application/json", Authorization: `Bearer ${value.key}` },
        redirect: "error", signal: requestSignal,
      });
      if (!response.ok) throw response.status;
      return response.json();
    };
    if (provider === "commandcode") return await commandCode(get);
    if (provider === "deepseek") return deepSeek(await get("https://api.deepseek.com/user/balance"));
    return goUsage((await get("https://opencode.ai/zen/go/v1/usage"))?.usage);
  } catch (error) {
    return error === 401 || error === 403 ? { status: "login" } : unavailable;
  }
}
