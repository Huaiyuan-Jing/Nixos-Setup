import assert from "node:assert/strict";
import test from "node:test";
import { names } from "./panel.mjs";
import { formatReport } from "./report.mjs";
import { createUsageCache, planUsageTool, serverReaders } from "./tool.mjs";

const live = () => new AbortController().signal;

test("a reading is reused for 60 seconds from completion", async () => {
  let t = 0, calls = 0;
  const cache = createUsageCache({ openai: async () => {
    calls++;
    t += 100;
    return { status: "login" };
  } }, { now: () => t });
  await cache.read(live());
  t = 60_099;
  await cache.read(live());
  assert.equal(calls, 1);
  t++;
  await cache.read(live());
  assert.equal(calls, 2);
});

test("concurrent calls share one request per provider", async () => {
  const pending = Promise.withResolvers();
  let starts = 0;
  const cache = createUsageCache({ openai: () => { starts++; return pending.promise; } });
  const both = Promise.all([cache.read(live()), cache.read(live())]);
  pending.resolve({ status: "login" });
  assert.deepEqual(await both, [{ openai: { status: "login" } }, { openai: { status: "login" } }]);
  assert.equal(starts, 1);
});

test("hung and failing readers cannot block other results", async () => {
  const cache = createUsageCache({
    openai: () => new Promise(() => {}),
    deepseek: () => { throw new Error("offline"); },
    commandcode: async () => ({ status: "ready", balances: ["USD 1.00"] }),
  }, { timeoutMs: 20 });
  assert.deepEqual(await cache.read(live()), {
    openai: { status: "unavailable" },
    deepseek: { status: "unavailable" },
    commandcode: { status: "ready", balances: ["USD 1.00"] },
  });
});

test("aborting one caller ends its wait but preserves the shared read", async () => {
  const pending = Promise.withResolvers();
  let starts = 0;
  const cache = createUsageCache({ openai: () => { starts++; return pending.promise; } });
  const stop = new AbortController();
  const first = cache.read(stop.signal);
  stop.abort();
  await assert.rejects(first, { name: "AbortError" });
  pending.resolve({ status: "login" });
  assert.deepEqual(await cache.read(live()), { openai: { status: "login" } });
  assert.equal(starts, 1);
});

test("server covers panel providers; GO prefers Console limits then its own connection", async () => {
  let lookups = 0;
  const connection = { active: async () => { lookups++; return undefined; } };
  const go = { weekly: { percent: 40, resetsAt: 1_900_000_000_000 } };
  const readers = limits => serverReaders({ connection, limits, velaPath: "/bin/false" });
  assert.deepEqual(Object.keys(readers()).sort(), Object.keys(names).sort());
  for (const response of [{ data: { go } }, { go }]) {
    assert.deepEqual(await readers(async () => response)["opencode-go"](live()),
      { status: "ready", windows: [{ label: "weekly", usedPercent: 40, resetsAt: 1_900_000_000_000 }] });
  }
  assert.equal(lookups, 0);
  for (const limits of [undefined, async () => ({}), async () => { throw new Error("offline"); }]) {
    assert.deepEqual(await readers(limits)["opencode-go"](live()), { status: "hidden" });
  }
  assert.equal(lookups, 3);
});

test("plan_usage is a direct, input-free tool returning the formatted report", async () => {
  const readings = { deepseek: { status: "ready", balances: ["CNY 1.00"] } };
  const now = Date.UTC(2026, 11, 15, 14, 32);
  const tool = planUsageTool({ cache: { read: async () => readings }, now: () => now, timeZone: "UTC" });
  assert.equal(tool.name, "plan_usage");
  assert.deepEqual(tool.options, { codemode: false });
  assert.deepEqual(tool.input, { type: "object", properties: {}, additionalProperties: false });
  assert.match(tool.description, /OpenCode provider ID/);
  assert.deepEqual(await tool.execute({}, { signal: live() }), { content: formatReport(readings, now, "UTC") });
});
