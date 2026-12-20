export const names = {
  openai: "Codex",
  "claude-agent": "Claude",
  opendesign: "OpenDesign",
  "opencode-go": "OpenCode GO",
  commandcode: "Command Code",
  deepseek: "DeepSeek",
};

export function ordered(readings, current) {
  const visible = Object.keys(names).filter(id => readings[id] && readings[id].status !== "hidden");
  return visible.includes(current) ? [current, ...visible.filter(id => id !== current)] : visible;
}

export function usageHint(reading) {
  if (reading.status === "expired") return "Expired · open claude → /usage";
  if (reading.planOnly) return reading.status === "login" ? "Reconnect Codex (legacy)" : "ChatGPT → Settings → Usage";
  return reading.status === "login" ? "Login required" : "Usage unavailable";
}

const percentFormat = new Intl.NumberFormat("en-US", { maximumFractionDigits: 1 });
export function footer(reading) {
  if (reading?.status !== "ready") return "";
  const first = reading.windows?.[0];
  const value = first ? `${first.label} ${percentFormat.format(first.usedPercent)}% used` : reading.balances?.[0];
  return value ? (reading.planOnly ? "Plan · " : "") + value + (reading.cached ? " (cached)" : "") : "";
}
const timeFormat = new Intl.DateTimeFormat("en-US", {
  month: "short", day: "numeric", hour: "2-digit", minute: "2-digit", hourCycle: "h23",
});

function resetLabel(reset, now, label) {
  const minutes = Math.max(0, Math.ceil((reset - now) / 60_000));
  const days = Math.floor(minutes / 1440);
  const hours = Math.floor(minutes / 60) % 24;
  const duration = days ? `${days}d ${hours}h` : hours ? `${hours}h ${minutes % 60}m` : `${minutes}m`;
  const stamp = timeFormat.format(reset).replace(/, /g, " ");
  const countdown = ` · ${duration}`;
  const space = 34 - label.length - countdown.length;
  if (space > stamp.length) return `${countdown} ${stamp}`;
  return space >= 6 ? `${countdown} ${stamp.slice(-5)}` : countdown;
}

export function formatWindow(window, now) {
  const used = window.usedPercent;
  const filled = used > 0 ? Math.max(1, Math.round(used * 12 / 100)) : 0;
  return {
    label: window.label,
    fill: "━".repeat(filled),
    empty: "─".repeat(12 - filled),
    percent: `${percentFormat.format(used)}% used`,
    reset: window.resetsAt === null ? "" : resetLabel(window.resetsAt, now, window.label),
    tone: used >= 90 ? "error" : used >= 70 ? "warning" : "success",
  };
}

// One request per provider at a time, including manual refreshes. A workspace
// change invalidates only Vela, even if the previous CLI call is still exiting.
export function createPoller(readers, publish) {
  const running = new Map();
  let disposed = false;
  async function poll(id) {
    if (disposed || running.has(id)) return;
    const controller = new AbortController();
    running.set(id, controller);
    const signal = AbortSignal.any([controller.signal, AbortSignal.timeout(15_000)]);
    let result;
    try {
      result = await readers[id](signal);
    } catch {
      result = { status: "unavailable" };
    } finally {
      if (running.get(id) === controller) running.delete(id);
    }
    if (!controller.signal.aborted) publish(id, result);
  }
  return {
    refresh() {
      for (const id of Object.keys(readers)) void poll(id);
    },
    restart(id) {
      running.get(id)?.abort();
      running.delete(id);
      void poll(id);
    },
    dispose() {
      disposed = true;
      for (const controller of running.values()) controller.abort();
      running.clear();
    },
  };
}
