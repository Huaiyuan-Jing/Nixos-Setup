import assert from "node:assert/strict";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { cached, commandCodeModels, openDesignModels, workspace as readWorkspace } from "./models.mjs";

const signal = new AbortController().signal;
const workspace = "team";
const row = (id, extra) => ({
  id, kind: "chat", enabled: true, context_length: 1_000_000, max_completion_tokens: 64_000,
  architecture: { input_modalities: ["text", "image"], output_modalities: ["text"] }, ...extra,
});
const covered = id => ({
  schemaVersion: 1, workspaceId: workspace, modelId: id, modelCovered: true,
  codingPlan: { workspaceId: workspace, tier: "plus", eligible: true },
  funding: "coding_plan", fundingCheck: "available",
});
const list = (data, check) => openDesignModels({
  workspace, key: "fixture", signal, check, request: async () => Response.json({ data }),
});

test("OpenDesign hides every model the plan does not confirm", async () => {
  const answers = {
    good: covered("good"),
    uncovered: { ...covered("uncovered"), modelCovered: false },
    wallet: { ...covered("wallet"), funding: "wallet" },
    exhausted: { ...covered("exhausted"), fundingCheck: "unavailable" },
    elsewhere: { ...covered("elsewhere"), workspaceId: "other" },
    mismatched: covered("good"),
    free: { ...covered("free"), codingPlan: { ...covered("free").codingPlan, tier: "free" } },
    ineligible: { ...covered("ineligible"), codingPlan: { ...covered("ineligible").codingPlan, eligible: false } },
  };
  const models = await list(Object.keys(answers).map(id => row(id)), async id => answers[id]);
  assert.deepEqual(models.map(model => model.id), ["good"]);
});

test("a failed coverage check is never cached as an answer", async t => {
  const dir = await mkdtemp(join(tmpdir(), "pi-plans-"));
  t.after(() => rm(dir, { recursive: true }));
  const ids = ["a", "b"];
  const start = (hours, check) => cached({
    file: join(dir, "plan.json"), scope: workspace, now: () => hours * 3600_000,
    load: () => list(ids.map(id => row(id)), check),
  }).then(models => models.map(model => model.id));

  assert.deepEqual(await start(1, async id => id === "a" ? covered(id) : null), ["a"]);
  assert.deepEqual(await start(1, async id => covered(id)), ids);
  assert.deepEqual(await start(8, async () => null), ids);
  assert.deepEqual(await start(8, async id => id === "b" ? covered(id) : null), ["b"]);
  assert.deepEqual(await start(8, async id => ({ ...covered(id), modelCovered: false })), []);
});

test("OpenDesign lists a covered model that no other catalog knows", async () => {
  const id = "brand-new-model-9";
  assert.deepEqual(await list([row(id, { supports_reasoning: true })], async id => covered(id)), [{
    id, name: id, reasoning: true, cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
    input: ["text", "image"], contextWindow: 1_000_000, maxTokens: 64_000,
    compat: { supportsStore: false, supportsDeveloperRole: false, maxTokensField: "max_tokens" },
  }]);
});

test("OpenDesign checks only enabled text chat models", async () => {
  const seen = [];
  await list([
    row("chat"), row("chat"), { id: "bare" }, row("--flag"), row("clip", { kind: "video" }), row("off", { enabled: false }),
    row("draw", { architecture: { input_modalities: ["text"], output_modalities: ["image"] } }),
  ], async id => { seen.push(id); return covered(id); });
  assert.deepEqual(seen, ["chat"]);
});

test("OpenDesign tells a rejected login from an outage", async () => {
  const start = status => openDesignModels({
    workspace, key: "fixture", signal, check: covered,
    request: async (url, { headers, redirect }) => {
      assert.equal(url, "https://amr-link.open-design.ai/v1/models");
      assert.equal(headers["x-vela-workspace-id"], workspace);
      assert.equal(redirect, "error");
      return new Response(null, { status });
    },
  });
  assert.deepEqual(await start(401), []);
  await assert.rejects(start(503));
});

test("a missing or malformed workspace ID counts as unset", async t => {
  const dir = await mkdtemp(join(tmpdir(), "pi-plans-"));
  const saved = process.env.XDG_CONFIG_HOME;
  t.after(() => {
    if (saved === undefined) delete process.env.XDG_CONFIG_HOME; else process.env.XDG_CONFIG_HOME = saved;
    return rm(dir, { recursive: true });
  });
  process.env.XDG_CONFIG_HOME = dir;
  assert.equal(await readWorkspace(), "");
  await mkdir(join(dir, "opendesign"));
  for (const [text, id] of [["fixture-team\n", "fixture-team"], ["a / b\n", ""]]) {
    await writeFile(join(dir, "opendesign/workspace"), text);
    assert.equal(await readWorkspace(), id);
  }
});

test("Command Code picks the endpoint and always sends a session ID", async () => {
  const baseUrl = "https://api.commandcode.ai/provider/v1";
  const models = await commandCodeModels({
    baseUrl, key: "fixture", signal,
    known: new Map([["known", { maxTokens: 99, input: ["text", "image"], reasoning: true }]]),
    request: async (url, options) => {
      assert.equal(url, `${baseUrl}/models`);
      assert.equal(options.redirect, "error");
      return Response.json({ data: [
        { id: "lab/Known", context_length: 10, supported_endpoints: ["/chat/completions", "/messages"] },
        { id: "claude-new", context_length: 20, supported_endpoints: ["/messages"] },
        { id: "decision", context_length: 30, supported_endpoints: ["/systemone"] },
      ] });
    },
  });
  assert.deepEqual(models.map(({ id, api, baseUrl, maxTokens }) => [id, api, baseUrl, maxTokens]), [
    ["lab/Known", "openai-completions", undefined, 99],
    ["claude-new", "anthropic-messages", "https://api.commandcode.ai/provider", 32_000],
  ]);
  assert.ok(models.every(model => model.compat.sendSessionAffinityHeaders));
});

test("a list is reused for 6 hours, survives an outage for 24 and never changes login", async t => {
  const dir = await mkdtemp(join(tmpdir(), "pi-plans-"));
  t.after(() => rm(dir, { recursive: true }));
  const file = join(dir, "cache", "plan.json");
  const hour = 3600_000;
  let calls = 0;
  const at = (hours, load, extra) => cached({
    file, scope: [workspace, "fixture-key"], now: () => hours * hour, load: () => { calls++; return load(); }, ...extra,
  });
  const ok = async () => [{ id: "a" }];
  const down = async () => { throw new Error("down"); };

  assert.deepEqual(await at(1, down), []);
  assert.deepEqual(await at(1, ok), [{ id: "a" }]);
  assert.doesNotMatch(await readFile(file, "utf8"), /fixture-key/);
  calls = 0;
  assert.deepEqual(await at(6.9, down), [{ id: "a" }]);
  assert.equal(calls, 0);
  assert.deepEqual(await at(24.9, down), [{ id: "a" }]);
  assert.equal(calls, 1);
  assert.deepEqual(await at(20, ok, { offline: true }), [{ id: "a" }]);
  assert.equal(calls, 1);
  assert.deepEqual(await at(25, down), []);
  for (const scope of [["other", "fixture-key"], [workspace, "rotated"]]) {
    assert.deepEqual(await at(2, down, { scope }), []);
  }
  assert.deepEqual(await at(8, async () => []), []);
  assert.deepEqual(await at(8, down), []);
});
