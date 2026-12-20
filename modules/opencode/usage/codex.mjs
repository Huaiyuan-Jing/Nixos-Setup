import { Buffer } from "node:buffer";

const usageURL = "https://chatgpt.com/backend-api/wham/usage";
const codexLogin = value => value?.type === "oauth" &&
  ["chatgpt-browser", "chatgpt-headless"].includes(value.methodID) &&
  typeof value.metadata?.accountID === "string" && value.metadata.accountID &&
  typeof value.access === "string" && value.access.length > 0;

// Only a local matching hint, never authorization. The usage service validates
// the Codex login. A label, connection order or shared provider is not identity.
function matchesProfile(value, email) {
  if (!codexLogin(value)) return false;
  try {
    const claims = JSON.parse(Buffer.from(value.access.split(".")[1], "base64url").toString());
    return claims["https://api.openai.com/profile"]?.email?.toLowerCase() === email;
  } catch {
    return false;
  }
}

async function planConnection(connection, active, email) {
  if (!email || !connection.list) return;
  const others = (await connection.list("openai")).filter(c =>
    c.type === "credential" && c.method === "oauth" && c.id !== active.id && !c.status);
  if (others.length !== 1) return;
  const value = await connection.resolve(others[0]);
  if (matchesProfile(value, email)) return { target: others[0], value };
}

async function requestUsage(connection, { target, value, email }, signal, fetchImpl) {
  const account = value.metadata.accountID;
  const request = credential => fetchImpl(usageURL, {
    headers: {
      Accept: "application/json",
      Authorization: `Bearer ${credential.access}`,
      "ChatGPT-Account-Id": account,
    },
    redirect: "error",
    signal,
  });
  let response = await request(value);
  if (response.status === 401 && Number.isFinite(value.expires) && value.expires > 0) {
    const body = await response.json().catch(() => null);
    if (body?.error?.code === "token_expired" && !signal.aborted) {
      // Ask OpenCode to renew only the generation that failed. Stock builds
      // ignore the hint, so never replay an unchanged token.
      const next = await connection.resolve({ ...target, rejectedCodexExpiry: value.expires });
      if (!signal.aborted && codexLogin(next) && next.access !== value.access &&
          next.metadata.accountID === account && (!email || matchesProfile(next, email))) {
        response = await request(next);
      }
    }
  }
  if (response.status === 401 || response.status === 403) return { status: "login" };
  if (!response.ok) return { status: "unavailable" };
  const data = await response.json();
  if (data?.account_id != null && data.account_id !== account) return { status: "unavailable" };
  if (email && data?.email != null && data.email.toLowerCase() !== email) return { status: "unavailable" };
  const limits = data?.rate_limit;
  const windows = [limits?.primary_window, limits?.secondary_window].map(parseWindow).filter(Boolean);
  if (!windows.length) return { status: "unavailable" };
  const tier = data.plan_type;
  const plan = typeof tier === "string" && /^[a-z0-9_-]{1,24}$/i.test(tier) ? tier : null;
  return { status: "ready", plan, windows };
}

function parseWindow(window) {
  const usedPercent = window?.used_percent;
  if (!Number.isFinite(usedPercent) || usedPercent < 0 || usedPercent > 100) return null;
  const seconds = window.limit_window_seconds;
  if (!Number.isSafeInteger(seconds) || seconds <= 0) return null;
  const label = seconds === 604800 ? "weekly" : seconds % 3600 === 0 ? `${seconds / 3600}h`
    : seconds % 60 === 0 ? `${seconds / 60}m` : `${seconds}s`;
  const reset = window.reset_at;
  const resetsAt = Number.isSafeInteger(reset) && reset > 0 && reset <= 8640000000000 ? reset * 1000 : null;
  return { label, usedPercent, resetsAt };
}

// Server only. Resolve on each poll so OpenCode owns both account selection and OAuth renewal.
export async function readUsage(connection, signal, fetchImpl = fetch) {
  try {
    const active = await connection.active("openai");
    if (!active) return { status: "hidden" };
    const credential = await connection.resolve(active);
    const timeout = AbortSignal.any([signal, AbortSignal.timeout(10_000)]);
    if (credential?.type === "oauth" && credential.methodID === "chatgpt-token-sharing") {
      // Sign in with ChatGPT permits inference, not calls to the Codex backend.
      const email = credential.metadata?.email?.toLowerCase();
      const match = await planConnection(connection, active, email);
      if (!match) return { status: "unavailable", planOnly: true };
      const result = await requestUsage(connection, { ...match, email }, timeout, fetchImpl);
      return { ...result, planOnly: true };
    }
    if (!codexLogin(credential)) return { status: "login" };
    return await requestUsage(connection, { target: active, value: credential }, timeout, fetchImpl);
  } catch {
    // Neither provider errors nor connection details belong in the RPC response.
    return { status: "unavailable" };
  }
}
