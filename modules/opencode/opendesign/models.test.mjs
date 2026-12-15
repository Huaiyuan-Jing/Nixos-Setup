import test from "node:test";
import assert from "node:assert/strict";
import { candidates, discover, eligible, inventory } from "./models.mjs";

const workspace = "team";
const flash = "deepseek-v4.1-flash-1214";
const covered = {
  schemaVersion: 1, workspaceId: workspace, modelId: flash, modelCovered: true,
  codingPlan: { workspaceId: workspace, tier: "plus", eligible: true },
  funding: "coding_plan", fundingCheck: "available",
};
const model = {
  id: flash, name: "DeepSeek V4.1 Flash 1214", limit: { context: 1048576, output: 64000 },
  capabilities: { tools: true, input: ["text", "image"], output: ["text"] },
};
const source = { get: name => name === "opencode-go" && { models: new Map([
  ["deepseek-v4.1-flash", model], ["glm-5.4", { ...model, name: "GLM" }],
  ["chat", { ...model, capabilities: { ...model.capabilities, tools: false } }],
  ["draw", { ...model, capabilities: { ...model.capabilities, output: ["image"] } }],
]) } };

test("requires an exact model and workspace match, Plus and current plan funding", () => {
  assert.ok(eligible(covered, workspace, flash));
  for (const override of [
    { workspaceId: "other" }, { modelId: "other" }, { modelCovered: false },
    { funding: "wallet" }, { funding: undefined }, { fundingCheck: "unavailable" },
    { codingPlan: { ...covered.codingPlan, tier: "free" } },
    { codingPlan: { ...covered.codingPlan, eligible: false } },
  ]) assert.equal(eligible({ ...covered, ...override }, workspace, flash), false);
});

test("only remote, enabled text tools with verified billing enter the inventory", async () => {
  const data = [flash, flash, "unknown", "draw", "chat", "glm-5.4"].map(id => ({ id }));
  data.push({ id: "deepseek-v4.1-flash-eco", enabled: false });
  const seen = [];
  const rows = candidates(data, source);
  const result = await discover(rows, workspace, async id => {
    seen.push(id);
    return id === flash ? covered : { ...covered, modelId: id, funding: "wallet" };
  });
  assert.deepEqual(seen.sort(), [flash, "glm-5.4"]);
  assert.deepEqual(result.map(m => m.id), [flash]);
  assert.ok(result[0].capabilities.input.includes("image"));
  assert.equal(result[0].limit.context, 1048576);
  assert.equal(result[0].name, model.name);
});

test("inventory distinguishes rejection from temporary failure, never follows redirects", async () => {
  const request = status => async (url, opts) => {
    assert.equal(url, "https://amr-link.open-design.ai/v1/models");
    assert.equal(opts.redirect, "error");
    assert.equal(opts.headers["x-vela-workspace-id"], workspace);
    return Response.json({ data: [] }, { status });
  };
  for (const status of [401, 403, 200])
    assert.deepEqual(await inventory(workspace, "fixture", new AbortController().signal, request(status)), []);
  await assert.rejects(inventory(workspace, "fixture", new AbortController().signal, request(503)));
});
