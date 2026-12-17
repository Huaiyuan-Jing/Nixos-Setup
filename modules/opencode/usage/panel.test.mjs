import assert from "node:assert/strict";
import test from "node:test";
import { formatWindow, footer, ordered, createPoller } from "./panel.mjs";

test("separates filled and empty cells for theme colors at both status boundaries", () => {
  for (const [usedPercent, tone, filled] of [[0, "success", 0], [69, "success", 8], [70, "warning", 8], [90, "error", 11], [100, "error", 12]]) {
    const meter = formatWindow({ label: "5h", usedPercent, resetsAt: null }, 0);
    assert.equal(meter.tone, tone);
    assert.equal(meter.fill, "━".repeat(filled));
    assert.equal(meter.empty, "─".repeat(12 - filled));
    assert.equal(meter.percent, `${usedPercent}% used`);
  }
});

test("model-specific reset keeps its countdown on one compact sidebar line", () => {
  const meter = formatWindow({ label: "weekly · Fable", usedPercent: 36, resetsAt: 302400000 }, 0);
  assert.match(meter.reset, /3d 12h/);
  assert.ok((meter.label + meter.reset).length <= 34);
});

test("active provider comes first; missing providers disappear and cannot leak into the footer", () => {
  const readings = {
    openai: { status: "ready", windows: [{ label: "weekly", usedPercent: 5 }] },
    commandcode: { status: "login" },
    "claude-agent": { status: "ready", windows: [{ label: "5h", usedPercent: 70 }] },
    deepseek: { status: "hidden" },
  };
  assert.deepEqual(ordered(readings, "claude-agent"), ["claude-agent", "openai", "commandcode"]);
  assert.equal(footer(readings.openai), "weekly 5% used");
  assert.equal(footer(readings.deepseek), "");
  assert.equal(footer({ status: "ready", balances: ["CNY 1.00"] }), "CNY 1.00");
});

test("one slow or failed service cannot block other results; no overlap or updates after disposal", async () => {
  const slow = Promise.withResolvers();
  let starts = 0;
  const seen = {};
  const poller = createPoller({
    a: () => { starts++; return slow.promise; },
    b: async () => { throw new Error("offline"); },
    c: async () => ({ status: "ready" }),
  }, (id, reading) => { seen[id] = reading; });
  poller.refresh();
  poller.refresh();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(starts, 1);
  assert.deepEqual(seen, { b: { status: "unavailable" }, c: { status: "ready" } });
  poller.dispose();
  slow.resolve({ status: "ready" });
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(seen.a, undefined);
});

test("a late Vela result cannot replace the new workspace reading", async () => {
  const old = Promise.withResolvers();
  let current = old.promise;
  const seen = [];
  const poller = createPoller({ opendesign: () => current }, (_, result) => seen.push(result));
  poller.refresh();
  current = Promise.resolve("new");
  poller.restart("opendesign");
  old.resolve("old");
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(seen, ["new"]);
  poller.dispose();
});
