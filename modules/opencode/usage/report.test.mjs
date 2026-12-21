import assert from "node:assert/strict";
import test from "node:test";
import { formatReport } from "./report.mjs";

const now = Date.UTC(2026, 11, 15, 14, 32);
const report = readings => formatReport(readings, now, "UTC");

test("CommandCode distinguishes subscription quota from the combined credit pool", () => {
  const commandcode = { status: "ready", windows: [{ label: "monthly", usedPercent: 25 }] };
  assert.match(report({ commandcode: { ...commandcode, subscriptionUsed: 90 } }), /monthly 25% .*subscription only ~90% used/);
  assert.match(report({ commandcode: { ...commandcode, subscriptionUsed: null } }), /subscription remaining unconfirmed/);
});

test("windows show plan, share used and both reset forms in panel order", () => {
  assert.equal(report({
    "claude-agent": { status: "ready", cached: true,
      windows: [{ label: "weekly · Opus", usedPercent: 80, resetsAt: null }] },
    openai: { status: "ready", plan: "plus", windows: [
      { label: "5h", usedPercent: 34, resetsAt: now + 130 * 60_000 },
      { label: "weekly", usedPercent: 61.24, resetsAt: now + 76 * 3_600_000 },
    ] },
  }), [
    "Plan usage at 2026-12-15 14:32 (UTC); percentages are the share used.",
    "openai [plus]: 5h 34% (resets in 2h10m, Dec 15 16:42); weekly 61.2% (resets in 3d4h, Dec 18 18:32)",
    "claude-agent: weekly · Opus 80% (no reset time) (cached)",
  ].join("\n"));
});

test("balances and errors are distinct from missing connections", () => {
  assert.deepEqual(report({
    opendesign: { status: "hidden" },
    deepseek: { status: "ready", balances: ["CNY 41.20", "USD 3.00"] },
    "opencode-go": { status: "login" },
    commandcode: { status: "unavailable" },
    openai: { status: "ready", windows: [] },
  }).split("\n").slice(1), [
    "openai: usage unavailable",
    "opencode-go: login required",
    "commandcode: usage unavailable",
    "deepseek: balance CNY 41.20, USD 3.00 (pay-as-you-go, no reset)",
  ]);
});

test("past resets never show negative durations", () => {
  const openai = { status: "ready", windows: [{ label: "weekly", usedPercent: 100, resetsAt: now - 1 }] };
  assert.equal(report({ openai }).split("\n")[1], "openai: weekly 100% (resets now)");
});

test("the shared plan is not an app quota and a stale Claude session has a renewal hint", () => {
  const text = report({
    openai: { status: "ready", planOnly: true, windows: [{ label: "weekly", usedPercent: 45, resetsAt: null }] },
    "claude-agent": { status: "expired" },
  });
  assert.match(text, /openai: weekly 45% .*Codex plan; app limits may differ/);
  assert.match(text, /claude-agent: expired .*claude → \/usage/);
  assert.match(report({ openai: { status: "unavailable", planOnly: true } }), /ChatGPT → Settings → Usage/);
});

test("no connections produce one explanatory line", () => {
  const line = "No plan usage available: no provider is connected on this host.";
  assert.equal(report({}), line);
  assert.equal(report({ deepseek: { status: "hidden" } }), line);
});

test("unrelated fields never enter the report", () => {
  const openai = { status: "ready", token: "sk-secret",
    windows: [{ label: "5h", usedPercent: 1, resetsAt: null, key: "sk-other" }] };
  assert.doesNotMatch(report({ openai }), /sk-/);
});
