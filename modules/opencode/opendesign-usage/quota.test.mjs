import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { formatQuota, isWorkspaceID, parseSnapshot, readQuota, visibleQuota } from "./quota.mjs";

const workspaceID = "fixture-workspace";
const now = Date.parse("2030-01-01T00:00:00Z");
const window = { kind: "7d", remainingCredits: "50", limitCredits: "200", resetsAt: "2030-01-03T03:10:00Z" };
const snapshot = {
  schemaVersion: 1, billingScopeVersion: 2, workspaceId: workspaceID,
  billing: { planId: "plus" }, wallet: { balanceUsd: "99.00" }, designPlanWindows: [window],
};
const parse = (data) => parseSnapshot(JSON.stringify(data), workspaceID);

test("uses the 7d allowance, not the wallet, for the sidebar meter", () => {
  const quota = parse(snapshot);
  assert.deepEqual(quota, { remainingPercent: 25, resetsAt: 1893640200000 });
  const formatted = formatQuota(quota, now);
  assert.equal(formatted.bar, "[█████████░░░]");
  assert.equal(formatted.label, "25% left");
  assert.equal(formatted.tone, "warning");
  assert.match(formatted.reset, /2d 3h/);
});

test("zero is a valid exhausted quota", () => {
  const quota = parse({ ...snapshot, designPlanWindows: [{ ...window, remainingCredits: "0" }] });
  assert.deepEqual(formatQuota(quota, now), {
    bar: "[████████████]", label: "0% left", reset: formatQuota(parse(snapshot), now).reset, tone: "error",
  });
});

test("rejects incorrect workspace and billing scope", () => {
  assert.equal(parse({ ...snapshot, workspaceId: "other" }), null);
  assert.equal(parse({ ...snapshot, billingScopeVersion: 1 }), null);
  assert.equal(parse({ ...snapshot, billing: { planId: "go" } }), null);
  assert.equal(parseSnapshot("broken", workspaceID), null);
});

test("requires exactly one valid 7d window", () => {
  for (const windows of [undefined, [{ ...window, kind: "5h" }], [window, window],
    [{ ...window, remainingCredits: "201" }], [{ ...window, limitCredits: "0" }],
    [{ ...window, remainingCredits: " 50" }], [{ ...window, remainingCredits: 50 }]]) {
    assert.equal(parse({ ...snapshot, designPlanWindows: windows }), null);
  }
});

test("omits an invalid reset without losing a valid quota", () => {
  const quota = parse({ ...snapshot, designPlanWindows: [{ ...window, resetsAt: "2030-02-30T03:10:00Z" }] });
  assert.deepEqual(quota, { remainingPercent: 25, resetsAt: null });
  assert.equal(formatQuota(quota, now).reset, "");
});

test("accepts only a bounded workspace identifier", () => {
  assert.equal(isWorkspaceID(workspaceID), true);
  for (const invalid of ["", "--help", "a / b", "a\nb", "a\n", "x".repeat(129)]) assert.equal(isWorkspaceID(invalid), false);
});

test("cached quota cannot cross workspaces or an already elapsed reset", () => {
  const quota = parse(snapshot);
  const state = { workspaceID, quota, cached: true };
  assert.equal(visibleQuota(state, "other", now), null);
  assert.equal(visibleQuota(state, workspaceID, quota.resetsAt), null);
  assert.equal(visibleQuota(state, workspaceID, now), quota);
});

test("CLI reader validates actual subprocess output and handles cancellation and failure", async (t) => {
  const dir = await mkdtemp(join(tmpdir(), "od-vela-fixture-"));
  t.after(() => rm(dir, { recursive: true }));
  const cli = join(dir, "vela");
  const controller = new AbortController();
  await writeFile(cli, `#!${process.execPath}
const expected = ['billing', 'workspace-snapshot', '--workspace-id', '${workspaceID}', '--format', 'json'];
if (JSON.stringify(process.argv.slice(2)) !== JSON.stringify(expected)) process.exit(2);
console.log(${JSON.stringify(JSON.stringify(snapshot))});
`, { mode: 0o700 });
  assert.deepEqual(await readQuota(cli, workspaceID, controller.signal), parse(snapshot));
  assert.equal(await readQuota(join(dir, "missing"), workspaceID, controller.signal), null);
  await writeFile(cli, `#!${process.execPath}\nsetTimeout(() => {}, 30000);\n`);
  const running = readQuota(cli, workspaceID, controller.signal);
  controller.abort();
  assert.equal(await running, null);
});
