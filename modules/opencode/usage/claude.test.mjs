import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { credentialsPath, fetchUsage, parseUsage, readCredentials, visibleUsage, claudeReader } from "./claude.mjs";
import { formatWindow } from "./panel.mjs";

const now = Date.parse("2030-01-01T00:00:00Z");
const reset = "2030-01-03T03:10:00.107930+00:00";
const resetMs = Date.parse("2030-01-03T03:10:00.107Z");
const weeklyAll = { kind: "weekly_all", group: "weekly", percent: 3, percent_precise: 2.2, resets_at: reset, scope: null };
const weeklyFable = {
  kind: "weekly_scoped", group: "weekly", percent: 4, percent_precise: 3.6, resets_at: reset,
  scope: { model: { id: null, display_name: "Fable" }, surface: null },
};
const parse = (data) => parseUsage(JSON.stringify(data));

test("reads weekly limits, labelling model-scoped rows", () => {
  assert.deepEqual(parse({ five_hour: null, limits: [weeklyAll, weeklyFable] }), {
    windows: [
      { label: "weekly", usedPercent: 2.2, resetsAt: resetMs },
      { label: "weekly · Fable", usedPercent: 3.6, resetsAt: resetMs },
    ],
  });
});

test("orders a five-hour limit before weekly ones", () => {
  const session = { kind: "five_hour", group: "five_hour", percent: 40, resets_at: reset, scope: null };
  assert.deepEqual(parse({ limits: [weeklyAll, session] }).windows.map((w) => [w.label, w.usedPercent]),
    [["5h", 40], ["weekly", 2.2]]);
});

test("falls back to five_hour/seven_day when limits are absent", () => {
  const usage = parse({ five_hour: { utilization: 10, resets_at: reset }, seven_day: { utilization: 20, resets_at: reset } });
  assert.deepEqual(usage.windows.map((w) => [w.label, w.usedPercent]), [["5h", 10], ["weekly", 20]]);
  assert.deepEqual(parse({ limits: [], seven_day: { utilization: 5, resets_at: reset } }).windows.map((w) => w.label), ["weekly"]);
});

test("returns null when nothing valid is present", () => {
  assert.equal(parseUsage("broken"), null);
  assert.equal(parse(null), null);
  assert.equal(parse({ five_hour: null, seven_day: null, limits: null }), null);
  for (const percent of [-1, 101, "3", NaN]) {
    assert.equal(parse({ limits: [{ ...weeklyAll, percent, percent_precise: percent }] }), null);
  }
});

test("skips invalid limits but keeps valid ones", () => {
  assert.deepEqual(parse({ limits: [{ ...weeklyAll, percent: 500, percent_precise: undefined }, weeklyFable] })
    .windows.map((w) => w.label), ["weekly · Fable"]);
});

test("drops limit kinds it does not recognise instead of calling them weekly", () => {
  const monthly = { kind: "monthly_all", group: "monthly", percent: 50, resets_at: reset, scope: null };
  assert.deepEqual(parse({ limits: [monthly, weeklyAll] }).windows.map((w) => w.label), ["weekly"]);
  assert.equal(parse({ limits: [monthly] }), null);
});

test("falls back to legacy fields when every limit is invalid", () => {
  assert.deepEqual(parse({ limits: [{ ...weeklyAll, percent: 500, percent_precise: undefined }], seven_day: { utilization: 7, resets_at: reset } })
    .windows.map((w) => [w.label, w.usedPercent]), [["weekly", 7]]);
});

test("keeps a row with an invalid reset, without a countdown", () => {
  const usage = parse({ limits: [{ ...weeklyAll, resets_at: "2030-02-30T03:10:00Z" }] });
  assert.deepEqual(usage.windows, [{ label: "weekly", usedPercent: 2.2, resetsAt: null }]);
  assert.equal(formatWindow(usage.windows[0], now).reset, "");
});

test("formats used percentage with bar and tone", () => {
  const warn = formatWindow({ label: "weekly", usedPercent: 75, resetsAt: resetMs }, now);
  assert.equal(warn.fill, "━━━━━━━━━");
  assert.equal(warn.percent, "75% used");
  assert.equal(warn.tone, "warning");
  assert.match(warn.reset, /2d 3h/);
  const zero = formatWindow({ label: "weekly", usedPercent: 0, resetsAt: null }, now);
  assert.equal(zero.empty, "────────────");
  assert.equal(zero.tone, "success");
  assert.equal(formatWindow({ label: "5h", usedPercent: 95, resetsAt: null }, now).tone, "error");
});

test("credentials path honours an absolute CLAUDE_CONFIG_DIR only", () => {
  assert.equal(credentialsPath({ CLAUDE_CONFIG_DIR: "/x" }, "/home/u"), "/x/.credentials.json");
  assert.equal(credentialsPath({ CLAUDE_CONFIG_DIR: "rel" }, "/home/u"), "/home/u/.claude/.credentials.json");
  assert.equal(credentialsPath({}, "/home/u"), "/home/u/.claude/.credentials.json");
});

test("reads credentials and rejects missing, malformed or oversized files", async (t) => {
  const dir = await mkdtemp(join(tmpdir(), "claude-usage-"));
  t.after(() => rm(dir, { recursive: true }));
  const file = join(dir, ".credentials.json");
  await writeFile(file, JSON.stringify({ claudeAiOauth: { accessToken: "tok", expiresAt: 123, subscriptionType: "max" } }));
  assert.deepEqual(await readCredentials(file), { token: "tok", expiresAt: 123, plan: "max" });
  assert.equal(await readCredentials(join(dir, "missing")), null);
  for (const body of ["{", "{}", JSON.stringify({ claudeAiOauth: { accessToken: "" } }),
    JSON.stringify({ claudeAiOauth: { accessToken: "tok", pad: "x".repeat(70 * 1024) } })]) {
    await writeFile(file, body);
    assert.equal(await readCredentials(file), null);
  }
});

test("fetches usage with OAuth headers and classifies failures", async () => {
  const signal = new AbortController().signal;
  const seen = [];
  const respond = (status, body) => async (url, init) => {
    seen.push({ url, init });
    return new Response(body, { status });
  };
  const ok = await fetchUsage("tok", signal, respond(200, JSON.stringify({ limits: [weeklyAll] })));
  assert.equal(ok.status, "ok");
  assert.equal(ok.usage.windows[0].label, "weekly");
  assert.equal(seen[0].url, "https://api.anthropic.com/api/oauth/usage");
  assert.equal(seen[0].init.headers.Authorization, "Bearer tok");
  assert.equal(seen[0].init.headers["anthropic-beta"], "oauth-2025-04-20");
  assert.equal(seen[0].init.signal instanceof AbortSignal, true);
  assert.equal(seen[0].init.redirect, "error");
  for (const status of [401, 403]) assert.deepEqual(await fetchUsage("tok", signal, respond(status, "{}")), { status: "auth" });
  assert.deepEqual(await fetchUsage("tok", signal, respond(500, "{}")), { status: "error" });
  assert.deepEqual(await fetchUsage("tok", signal, respond(200, "not json")), { status: "error" });
  assert.deepEqual(await fetchUsage("tok", signal, async () => { throw new Error("offline"); }), { status: "error" });
});

test("cached usage hides windows whose reset has passed", () => {
  const usage = { windows: [{ label: "5h", usedPercent: 1, resetsAt: now - 1 }, { label: "weekly", usedPercent: 2, resetsAt: now + 1 }] };
  assert.deepEqual(visibleUsage({ usage, cached: true }, now).windows.map((w) => w.label), ["weekly"]);
  assert.equal(visibleUsage({ usage: { windows: [usage.windows[0]] }, cached: true }, now), null);
  assert.equal(visibleUsage({ usage, cached: false }, now), usage);
  assert.equal(visibleUsage(null, now), null);
});

test("Claude caches temporary failures only for the same login and hides logout", async () => {
  let credentials = { token: "first", plan: "max" };
  let response = { status: "ok", usage: { windows: [{ label: "5h", usedPercent: 1, resetsAt: Date.now() + 60000 }] } };
  const read = claudeReader(async () => credentials, async () => response);
  const signal = new AbortController().signal;
  assert.equal((await read(signal)).status, "ready");
  response = { status: "error" };
  assert.equal((await read(signal)).cached, true);
  credentials = { token: "second", plan: "max" };
  assert.deepEqual(await read(signal), { status: "unavailable" });
  credentials = null;
  assert.deepEqual(await read(signal), { status: "hidden" });
});

test("a rejected Claude login clears the cached reading even if the window is still open", async () => {
  let response = { status: "ok", usage: { windows: [{ label: "weekly", usedPercent: 5, resetsAt: Date.now() + 60000 }] } };
  const read = claudeReader(async () => ({ token: "fixture" }), async () => response);
  const signal = new AbortController().signal;
  await read(signal);
  response = { status: "auth" };
  assert.deepEqual(await read(signal), { status: "login" });
  response = { status: "error" };
  assert.deepEqual(await read(signal), { status: "unavailable" });
});

test("local Claude expiry skips HTTP, drops cached usage and picks up native renewal", async () => {
  const credentials = { token: "original", expiresAt: Date.now() + 60000 };
  const calls = [];
  const read = claudeReader(async () => credentials, async token => {
    calls.push(token);
    return { status: "ok", usage: { windows: [{ label: "weekly", usedPercent: 42, resetsAt: Date.now() + 60000 }] } };
  });
  const signal = new AbortController().signal;
  assert.equal((await read(signal)).status, "ready");
  credentials.expiresAt = Date.now() - 1;
  assert.deepEqual(await read(signal), { status: "expired" });
  credentials.token = "renewed";
  credentials.expiresAt = Date.now() + 60000;
  assert.equal((await read(signal)).status, "ready");
  assert.deepEqual(calls, ["original", "renewed"]);
});
