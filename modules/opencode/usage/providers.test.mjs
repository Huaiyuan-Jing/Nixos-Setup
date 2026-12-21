import assert from "node:assert/strict";
import test from "node:test";
import { readProvider, goUsage } from "./providers.mjs";

const connection = {
  active: async (id) => ({ id }),
  resolve: async ({ id }) => ({ type: "key", key: `fixture-${id}` }),
};
const signal = new AbortController().signal;
const bill = {
  windowLimits: { fiveHour: { used: 3, cap: 12, resetAt: 1893640200000 }, weekly: { used: 0, cap: 10 } },
  credits: { monthlyCredits: 70, purchasedCredits: 5, freeCredits: 0 },
};

test("Command Code uses the selected organization and counts purchased credits once", async () => {
  const paths = [];
  const request = async (url, options) => {
    const target = new URL(url);
    if (target.origin !== "https://api.commandcode.ai" || options.redirect !== "error" ||
        options.headers.Authorization !== "Bearer fixture-commandcode") throw new Error("wrong request");
    paths.push(target.pathname + target.search);
    if (target.pathname.endsWith("whoami")) return Response.json({ data: { org: { id: "a/b" } } });
    return Response.json(target.pathname.endsWith("credits") ? bill : { totalCredits: 25 });
  };
  const result = await readProvider("commandcode", connection, signal, request);
  assert.deepEqual(paths, ["/alpha/whoami?limits=1", "/alpha/billing/credits?orgId=a%2Fb", "/alpha/usage/summary?orgId=a%2Fb"]);
  assert.deepEqual(result, { status: "ready", subscriptionUsed: 25 / 95 * 100, windows: [
    { label: "5h", usedPercent: 25, resetsAt: 1893640200000 },
    { label: "weekly", usedPercent: 0, resetsAt: null },
    { label: "monthly", usedPercent: 25, resetsAt: null },
  ] });
});

test("personal account keeps valid windows when the summary is unavailable", async () => {
  const result = await readProvider("commandcode", connection, signal, async (url) => {
    if (url.includes("whoami")) return Response.json({ user: { id: "personal" } });
    if (url.endsWith("/credits")) return Response.json(bill);
    throw new Error("offline");
  });
  assert.deepEqual(result.windows.map(w => w.label), ["5h", "weekly"]);
  assert.equal(result.subscriptionUsed, null);
});

test("Command Code never masks a rejected login with partial billing data", async () => {
  const result = await readProvider("commandcode", connection, signal, async (url) => {
    if (url.includes("whoami")) return Response.json({ user: { id: "personal" } });
    if (url.endsWith("/credits")) return Response.json(bill);
    return new Response(null, { status: 401 });
  });
  assert.deepEqual(result, { status: "login" });
});

test("ambiguous account scope never falls through to personal billing", async () => {
  let requests = 0;
  const result = await readProvider("commandcode", connection, signal, async () => {
    requests++;
    return Response.json({ org: {}, user: { id: "personal" } });
  });
  assert.deepEqual(result, { status: "unavailable" });
  assert.equal(requests, 1);
});

test("DeepSeek preserves separate currency balances and ignores untrusted fields", async () => {
  const result = await readProvider("deepseek", connection, signal, async (url) => {
    if (url !== "https://api.deepseek.com/user/balance") throw new Error("wrong URL");
    return Response.json({ balance_infos: [
      { currency: "CNY", total_balance: "10.20", granted_balance: "5" },
      { currency: "USD", total_balance: "0.00" },
      { currency: "bad\n", total_balance: "10" },
    ] });
  });
  assert.deepEqual(result, { status: "ready", balances: ["CNY 10.20", "USD 0.00"] });
});

test("absent integrations stay hidden, rejected keys get an actionable state", async () => {
  const missing = { active: async () => undefined };
  for (const id of ["openai", "commandcode", "deepseek", "opencode-go"]) {
    assert.deepEqual(await readProvider(id, missing, signal), { status: "hidden" });
  }
  const rejected = async () => new Response("private", { status: 401 });
  assert.deepEqual(await readProvider("deepseek", connection, signal, rejected), { status: "login" });
});

test("GO preserves native millisecond resets and rejects malformed percentages", () => {
  assert.deepEqual(goUsage({
    rolling: { percent: 0, resetsAt: 1893640200000 },
    weekly: { percent: 101 }, monthly: { percent: 100 },
  }), { status: "ready", windows: [
    { label: "rolling", usedPercent: 0, resetsAt: 1893640200000 },
    { label: "monthly", usedPercent: 100, resetsAt: null },
  ] });
});

test("GO keeps the usage but drops impossible and timezone-less reset times", () => {
  for (const resetsAt of ["2030-02-30T03:10:00Z", "2030-01-03T03:10:00"]) {
    const reading = goUsage({ weekly: { percent: 5, resetsAt } });
    assert.deepEqual(reading.windows, [{ label: "weekly", usedPercent: 5, resetsAt: null }]);
  }
});

test("GO key fallback uses only its own integration and parses ISO resets", async () => {
  const result = await readProvider("opencode-go", connection, signal, async (url, options) => {
    if (url !== "https://opencode.ai/zen/go/v1/usage" ||
        options.headers.Authorization !== "Bearer fixture-opencode-go") throw new Error("wrong connection");
    return Response.json({ usage: { weekly: { percent: 30, resetsAt: "2030-01-03T03:10:00Z" } } });
  });
  assert.equal(result.windows[0].resetsAt, 1893640200000);
});
