import { ordered, usageHint } from "./panel.mjs";

const percent = new Intl.NumberFormat("en-US", { maximumFractionDigits: 1 });

function reset(at, now, clock) {
  if (at == null) return "no reset time";
  if (at <= now) return "resets now";
  const minutes = Math.ceil((at - now) / 60_000);
  const hours = Math.floor(minutes / 60);
  const duration = hours >= 24 ? `${Math.floor(hours / 24)}d${hours % 24}h`
    : hours ? `${hours}h${minutes % 60}m` : `${minutes}m`;
  return `resets in ${duration}, ${clock.format(at).replace(", ", " ")}`;
}

function body(reading, now, clock) {
  if (reading.status !== "ready") {
    const hint = usageHint(reading);
    return reading.planOnly ? hint : hint[0].toLowerCase() + hint.slice(1);
  }
  if (reading.windows?.length) {
    return reading.windows.map(({ label, usedPercent, resetsAt }) =>
      `${label} ${percent.format(usedPercent)}% (${reset(resetsAt, now, clock)})`).join("; ");
  }
  if (reading.balances?.length) return `balance ${reading.balances.join(", ")} (pay-as-you-go, no reset)`;
  return "usage unavailable";
}

export function formatReport(readings, now, timeZone) {
  const ids = ordered(readings);
  if (!ids.length) return "No plan usage available: no provider is connected on this host.";
  const stamp = new Date(now).toLocaleString("sv-SE", { timeZone, dateStyle: "short", timeStyle: "short" });
  const clock = new Intl.DateTimeFormat("en-US", {
    timeZone, month: "short", day: "numeric", hour: "2-digit", minute: "2-digit", hourCycle: "h23",
  });
  const lines = [`Plan usage at ${stamp} (${timeZone ?? "local time"}); percentages are the share used.`];
  for (const id of ids) {
    const reading = readings[id];
    const plan = reading.plan ? ` [${reading.plan}]` : "";
    const scope = reading.planOnly && reading.status === "ready" ? " (Codex plan; app limits may differ)" : "";
    const subscription = reading.subscriptionUsed === undefined ? ""
      : reading.subscriptionUsed === null ? "; subscription remaining unconfirmed"
      : `; subscription only ~${percent.format(reading.subscriptionUsed)}% used`;
    lines.push(`${id}${plan}: ${body(reading, now, clock)}${subscription}${scope}${reading.cached ? " (cached)" : ""}`);
  }
  return lines.join("\n");
}
