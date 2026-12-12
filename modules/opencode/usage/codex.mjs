const usageURL = "https://chatgpt.com/backend-api/wham/usage";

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
    const account = credential?.metadata?.accountID;
    if (credential?.type !== "oauth" ||
        !["chatgpt-browser", "chatgpt-headless"].includes(credential.methodID) ||
        typeof account !== "string" || !account ||
        typeof credential.access !== "string" || !credential.access) return { status: "login" };

    const response = await fetchImpl(usageURL, {
      headers: {
        Accept: "application/json",
        Authorization: `Bearer ${credential.access}`,
        "ChatGPT-Account-Id": account,
      },
      redirect: "error",
      signal: AbortSignal.any([signal, AbortSignal.timeout(10_000)]),
    });
    if (response.status === 401 || response.status === 403) return { status: "login" };
    if (!response.ok) return { status: "unavailable" };
    const data = await response.json();
    const limits = data?.rate_limit;
    const windows = [limits?.primary_window, limits?.secondary_window].map(parseWindow).filter(Boolean);
    if (!windows.length) return { status: "unavailable" };
    const tier = data.plan_type;
    const plan = typeof tier === "string" && /^[a-z0-9_-]{1,24}$/i.test(tier) ? tier : null;
    return { status: "ready", plan, windows };
  } catch {
    // Neither provider errors nor connection details belong in the RPC response.
    return { status: "unavailable" };
  }
}
