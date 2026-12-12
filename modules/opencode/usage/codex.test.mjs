import assert from "node:assert/strict";
import test from "node:test";
import { readUsage } from "./codex.mjs";

const login = (id) => ({
  type: "oauth", methodID: "chatgpt-browser", access: `test-${id}`, metadata: { accountID: id },
});
const connection = (value) => ({
  active: async (provider) => provider === "openai" && value ? { id: "current" } : undefined,
  resolve: async (selected) => selected.id === "current" ? value : undefined,
});
const signal = new AbortController().signal;
const payload = {
  plan_type: "prolite",
  rate_limit: {
    primary_window: { limit_window_seconds: 18000, used_percent: 0, reset_at: 1800000000 },
    secondary_window: { limit_window_seconds: 604800, used_percent: 100, reset_at: 1800500000 },
  },
  email: "ignored@example.invalid",
};

test("exposes only plan and normalized windows, including 0 and 100 percent", async () => {
  const result = await readUsage(connection(login("a")), signal, async () => Response.json(payload));
  assert.deepEqual(result, {
    status: "ready", plan: "prolite",
    windows: [
      { label: "5h", usedPercent: 0, resetsAt: 1800000000000 },
      { label: "weekly", usedPercent: 100, resetsAt: 1800500000000 },
    ],
  });
});

test("picks up rotation and account switches without a plugin reload", async () => {
  let current = login("a");
  const source = { ...connection(current), resolve: async () => current };
  const calls = [];
  const request = async (url, { headers, redirect }) => {
    calls.push([url, headers.Authorization, headers["ChatGPT-Account-Id"], redirect]);
    return Response.json(payload);
  };
  await readUsage(source, signal, request);
  current = { ...login("a"), access: "renewed" };
  await readUsage(source, signal, request);
  current = login("b");
  await readUsage(source, signal, request);
  const url = "https://chatgpt.com/backend-api/wham/usage";
  assert.deepEqual(calls, [
    [url, "Bearer test-a", "a", "error"],
    [url, "Bearer renewed", "a", "error"],
    [url, "Bearer test-b", "b", "error"],
  ]);
});

test("missing, incompatible or incomplete login never makes a request", async () => {
  let calls = 0;
  for (const value of [{ type: "key" }, { ...login("a"), methodID: "chatgpt-token-sharing" },
    { ...login("a"), metadata: {} }, { ...login("a"), access: "" }]) {
    assert.deepEqual(await readUsage(connection(value), signal, async () => { calls++; }), { status: "login" });
  }
  assert.equal(calls, 0);
});

test("uses the actual window length and omits invalid data, including unsafe labels", async () => {
  const raw = {
    plan_type: "plan\ninvalid",
    rate_limit: {
      primary_window: { limit_window_seconds: 604800, used_percent: 15.5, reset_at: 1e50 },
      secondary_window: { limit_window_seconds: 18000, used_percent: -1 },
    },
  };
  assert.deepEqual(await readUsage(connection(login("a")), signal, async () => Response.json(raw)), {
    status: "ready", plan: null, windows: [{ label: "weekly", usedPercent: 15.5, resetsAt: null }],
  });
});

test("failed requests and invalid data return a safe status without old readings", async () => {
  const source = connection(login("a"));
  for (const status of [401, 403, 429, 500]) {
    const result = await readUsage(source, signal, async () => new Response("private", { status }));
    assert.deepEqual(result, { status: status === 401 || status === 403 ? "login" : "unavailable" });
  }
  for (const body of ["bad JSON", "{}", '{"rate_limit":{"primary_window":{"used_percent":101}}}']) {
    assert.deepEqual(await readUsage(source, signal, async () => new Response(body)), { status: "unavailable" });
  }
  const fail = async () => { throw new Error("private"); };
  assert.deepEqual(await readUsage(source, signal, fail), { status: "unavailable" });
  assert.deepEqual(await readUsage({ active: fail }, signal, fail), { status: "unavailable" });
});

test("cancelling a poll cancels the in-flight HTTP request", async () => {
  const controller = new AbortController();
  let aborted = false;
  const result = await readUsage(connection(login("a")), controller.signal, async (_, options) => {
    controller.abort();
    aborted = options.signal.aborted;
    options.signal.throwIfAborted();
  });
  assert.equal(aborted, true);
  assert.deepEqual(result, { status: "unavailable" });
});
