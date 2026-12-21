import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { ledger } from "./ledger.mjs";
import { calibrate, choose, hour } from "./router.mjs";
import { routing } from "./routing.mjs";

const now = Date.now();
const pro = "opendesign/deepseek-v4-pro";
const flash = "opendesign/deepseek-v4.1-flash-eco";
const gpt = "openai/gpt-6.3-astra";
const model = ref => {
  const [providerID, id] = ref.split("/");
  return { providerID, id, enabled: true, capabilities: { tools: true, input: ["text"] }, variants: [{ id: "high" }] };
};
const reading = (usedPercent = 10, resetsAt = now + 120 * hour) => ({
  status: "ready", windows: [{ label: "weekly", usedPercent, resetsAt }],
});
const base = {
  now, parent: "p", call: "1", kind: "implement", mode: "auto",
  readings: { opendesign: reading(), openai: reading() }, models: [flash, pro, gpt].map(model),
};
const empty = {
  tasks: () => ({ sizes: [], outcomes: [] }),
  window: () => ({ held: 0, rates: new Map() }),
};

test("capability and all funding windows are hard filters, even when weekly usage is zero", () => {
  const go = reading(0);
  go.windows.push({ label: "monthly", usedPercent: 100, resetsAt: now + hour });
  const request = { ...base, history: empty, kind: "scout", models: [model("opencode-go/deepseek-v4.1-flash")],
    readings: { "opencode-go": go } };
  assert.equal(choose(request), undefined);
  go.windows[1].usedPercent = 0;
  assert.ok(choose(request));
  go.cached = true;
  assert.equal(choose(request), undefined);
  assert.equal(choose({ ...base, history: empty, kind: "vision" }), undefined);
  assert.equal(choose({ ...base, history: empty, kind: "expert" }).id, gpt);
  assert.equal(choose({ ...base, history: empty, readings: { opendesign: reading(86) } }), undefined);
  assert.equal(choose({ ...base, history: empty, readings: { opendesign: reading(86, now + hour) } }).id, pro);
});

test("pressure and observed rework can independently change an assignment", () => {
  const request = { ...base, models: [gpt, "claude-agent/opus"].map(model), kind: "expert",
    readings: { openai: reading(), "claude-agent": reading() }, history: empty };
  assert.equal(choose(request).id, gpt);
  assert.equal(choose({ ...request, commander: "openai" }).id, "claude-agent/opus");
  assert.equal(choose({ ...request, history: { ...empty,
    window: p => ({ ...empty.window(), burn: p === "openai" ? 5 : .1 }),
  } }).id, "claude-agent/opus");
  assert.equal(choose({ ...request, history: { ...empty,
    tasks: (_, id) => ({ sizes: [], outcomes: id === gpt ? [0, 0, 0, 0] : [] }),
  } }).id, "claude-agent/opus");
});

test("mixed consumption needs anchors; external spend outliers do not determine prices", () => {
  const mixed = { usage: new Map([[pro, 2], [gpt, 3]]), delta: 17 };
  assert.equal(calibrate([mixed, mixed, mixed]).size, 0);
  const a = { usage: new Map([[pro, 1]]), delta: 1 };
  const b = { usage: new Map([[gpt, 1]]), delta: 5 };
  const rates = calibrate([a, a, a, b, b, b, mixed, { ...mixed, delta: 95 }]);
  assert.equal(rates.get(pro), 1);
  assert.equal(rates.get(gpt), 5);
});

function step(db, id, at, sessionID = "child") {
  const data = { sessionID, assistantMessageID: id, model: model(pro), started: at,
    tokens: { input: 70000, output: 5000, reasoning: 4000, cache: { read: 20000, write: 1000 } } };
  db.event({ type: "session.step.started", created: at, data });
  db.event({ type: "session.step.ended", created: at + 10, data });
}

test("snapshots join real step totals once, discard resets and measure hourly pace", () => {
  const db = ledger(":memory:");
  try {
    for (let i = 0; i <= 3; i++) {
      const at = now - (3 - i) * hour;
      if (i) {
        step(db, `m${i}`, at - 1000);
        step(db, `m${i}`, at - 1000);
      }
      db.snapshot({ opendesign: reading(2 * i) }, at);
    }
    const before = db.observations("opendesign", "weekly", now);
    assert.equal(before.rates.get(pro), 2);
    assert.equal(before.burn, 2);
    db.snapshot({ opendesign: reading(0, now + 168 * hour) }, now + hour);
    assert.equal(db.observations("opendesign", "weekly", now + hour).burn, null);
  } finally { db.close(); }
});

test("two projects share reservations until idle; feedback is parent-scoped and rework upgrades", () => {
  const dir = mkdtempSync(join(tmpdir(), "router-"));
  const a = ledger(join(dir, "ledger"));
  const b = ledger(join(dir, "ledger"));
  try {
    const limited = { ...base, readings: { opendesign: reading(84.7) } };
    assert.equal(a.reserve(limited), pro);
    assert.throws(() => b.reserve({ ...limited, call: "2" }), /No eligible/);
    a.launched("1", "child");
    step(b, "step", now + 1);
    assert.equal(b.observations("opendesign", "weekly", now).held, .2);
    assert.equal(a.feedback("p", "child", true), false);
    b.event({ type: "session.idle", created: now + 20, data: { sessionID: "child" } });
    assert.equal(a.observations("opendesign", "weekly", now + 20).held, 0);
    assert.equal(a.feedback("other", "child", true), false);
    assert.equal(a.feedback("p", "child", false), true);
    assert.equal(a.feedback("p", "child", true), false);
    assert.deepEqual(a.tasks("implement", pro), { sizes: [100000], outcomes: [0] });
    assert.equal(b.reserve({ ...base, child: "child", call: "3", now: now + 30 }), gpt);
    b.launched("3", null);
    assert.equal(a.observations("openai", "weekly", now + 30).held, 0);
  } finally {
    a.close();
    b.close();
    rmSync(dir, { recursive: true });
  }
});

test("native hooks preserve pins, shadow selection, launch metadata and explicit review", async () => {
  for (const mode of ["shadow", "auto"]) {
    const db = ledger(":memory:");
    const hooks = {};
    const tools = { subagent: { description: "" }, plan_usage: { execute: async () => ({ content: "report" }) } };
    const ctx = {
      location: { directory: "/test" }, event: { subscribe: async function* () {} },
      session: { get: async () => ({ model: model(gpt) }) }, model: { list: async () => ({ data: base.models }) },
      tool: {
        hook: (name, fn) => { hooks[name] = fn; },
        transform: fn => fn({ update: (id, change) => change(tools[id]), add: tool => { tools[tool.name] = tool; } }),
      },
    };
    const cleanup = await routing(ctx, { read: async () => base.readings }, mode, db);
    try {
      const e = { tool: "subagent", sessionID: "parent", id: "c", messageID: "m",
        input: { agent: "general", description: "[implement] task", model: gpt } };
      await hooks["execute.before"](e);
      assert.equal(e.input.model, gpt);
      assert.deepEqual(db.recent("parent"), []);
      delete e.input.model;
      await hooks["execute.before"](e);
      assert.equal(e.input.model, mode === "auto" ? pro : undefined);
      hooks["execute.after"]({ ...e, result: { metadata: { sessionID: "child" } } });
      db.event({ type: "session.idle", created: Date.now(), data: { sessionID: "child" } });
      await tools.plan_feedback.execute({ sessionID: "child", result: "accepted" }, e);
      assert.match((await tools.plan_usage.execute({}, e)).content, /suggested opendesign\/deepseek-v4-pro; accepted/);
    } finally { cleanup(); }
  }
});
