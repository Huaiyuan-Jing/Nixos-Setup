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
  for (const value of [{ type: "key" }, { ...login("a"), methodID: "unknown" },
    { ...login("a"), metadata: {} }, { ...login("a"), access: "" }]) {
    assert.deepEqual(await readUsage(connection(value), signal, async () => { calls++; }), { status: "login" });
  }
  assert.equal(calls, 0);
});

function sharing(other, email = payload.email) {
  const active = { type: "credential", method: "oauth", id: "chatgpt" };
  return {
    active: async () => active,
    list: async () => [active, { ...active, id: "codex" }, { ...active, id: "key", method: "key" }],
    resolve: async ({ id }) => id === "codex" ? other : {
      type: "oauth", methodID: "chatgpt-token-sharing", access: "inference-only", metadata: { email },
    },
  };
}

function profiled(email = payload.email) {
  const claims = { "https://api.openai.com/profile": { email } };
  return { ...login("one"), access: `fixture.${Buffer.from(JSON.stringify(claims)).toString("base64url")}.test` };
}

test("ChatGPT sign-in reads only the matching Codex plan, without switching or disclosing identity", async () => {
  const other = profiled();
  const calls = [];
  const result = await readUsage(sharing(other, payload.email.toUpperCase()), signal, async (_, init) => {
    calls.push([init.headers.Authorization, init.headers["ChatGPT-Account-Id"]]);
    return Response.json(payload);
  });
  assert.deepEqual(calls, [[`Bearer ${other.access}`, "one"]]);
  assert.equal(result.status, "ready");
  assert.equal(result.planOnly, true);
  assert.equal(result.plan, "prolite");
  assert.doesNotMatch(JSON.stringify(result), /fixture|inference-only|@/);
});

test("ChatGPT alone, ambiguous logins and different profiles never query a guessed account", async () => {
  let calls = 0;
  const ambiguous = sharing(profiled());
  const entries = await ambiguous.list();
  ambiguous.list = async () => [...entries, { ...entries[1], id: "another" }];
  for (const source of [
    sharing(undefined), sharing(login("unknown")), sharing(profiled("other@example.invalid")),
    sharing(profiled(), ""), ambiguous, sharing({ ...profiled(), methodID: "chatgpt-token-sharing" }),
  ]) {
    const result = await readUsage(source, signal, async () => { calls++; });
    assert.deepEqual(result, { status: "unavailable", planOnly: true });
  }
  assert.equal(calls, 0);
  for (const field of [{ email: "other@example.invalid" }, { account_id: "other" }]) {
    const result = await readUsage(sharing(profiled()), signal, async () => Response.json({ ...payload, ...field }));
    assert.deepEqual(result, { status: "unavailable", planOnly: true });
  }
});

test("early expiry requests one managed renewal and retries only with a new token for the same account", async () => {
  const original = { ...login("a"), expires: Date.now() + 100_000 };
  const renewed = { ...original, access: "renewed" };
  for (const next of [original, renewed, login("b"), { ...renewed, methodID: "chatgpt-token-sharing" }]) {
    const resolutions = [], requests = [];
    const source = { ...connection(original), resolve: async c => {
      resolutions.push(c);
      return c.rejectedCodexExpiry ? next : original;
    } };
    const result = await readUsage(source, signal, async (_, init) => {
      requests.push(init.headers.Authorization);
      return Response.json({ error: { code: "token_expired" } }, { status: 401 });
    });
    assert.equal(result.status, "login");
    assert.deepEqual(resolutions, [{ id: "current" }, { id: "current", rejectedCodexExpiry: original.expires }]);
    assert.deepEqual(requests, next === renewed ? ["Bearer test-a", "Bearer renewed"] : ["Bearer test-a"]);
  }
});

test("only an explicit expiry renews the saved Codex connection, not the active ChatGPT login", async () => {
  const original = { ...profiled(), expires: Date.now() + 60_000 };
  const next = { ...original, access: original.access + "-renewed" };
  for (const code of ["token_expired", "invalid_scope"]) {
    const source = sharing(original);
    const resolve = source.resolve;
    const renewals = [];
    source.resolve = async c => {
      if (!c.rejectedCodexExpiry) return resolve(c);
      renewals.push(c.id);
      return next;
    };
    const result = await readUsage(source, signal, async (_, init) =>
      init.headers.Authorization === `Bearer ${next.access}` ? Response.json(payload) :
        Response.json({ error: { code } }, { status: 401 }));
    assert.deepEqual(renewals, code === "token_expired" ? ["codex"] : []);
    assert.equal(result.status, code === "token_expired" ? "ready" : "login");
    assert.equal(result.planOnly, true);
  }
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
