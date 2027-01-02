import assert from "node:assert/strict";
import test from "node:test";
import { readUsage } from "./usage.mjs";

const login = key => ({ type: "api_key", key });
const logins = { commandcode: login("cc-key"), "opencode-go": login("go-key"), opendesign: login("od-key") };
const reset = 1893640200000;
const bill = {
  windowLimits: { fiveHour: { used: 3, cap: 12, resetAt: reset }, weekly: { used: 0, cap: 10 } },
  credits: { monthlyCredits: 75, purchasedCredits: 5 },
};
const go = { usage: { rolling: { percent: 30, resetsAt: "2030-01-03T03:10:00Z" } } };

// Answers by URL fragment: a status to fail with, or a body.
const serve = (answers, seen = []) => async (url, { headers, redirect }) => {
  assert.equal(redirect, "error");
  assert.equal(headers.Authorization, url.startsWith("https://opencode.ai/") ? "Bearer go-key" : "Bearer cc-key");
  seen.push(url);
  const answer = Object.entries({ whoami: { user: { id: "me" } }, credits: bill, summary: { totalCredits: 25 }, go, ...answers })
    .find(([part]) => url.includes(part))[1];
  return typeof answer === "number" ? new Response("private", { status: answer }) : Response.json(answer);
};

test("every plan reports its windows, and only the Command Code month is an estimate", async () => {
  const { commandcode, "opencode-go": openCode, opendesign } = await readUsage(logins, "fixture-team", serve({}));
  assert.equal(commandcode.status, "ready");
  assert.equal(commandcode.cached, false);
  assert.deepEqual(commandcode.windows, [
    { label: "5h", usedPercent: 25, resetsAt: reset, estimated: false },
    { label: "weekly", usedPercent: 0, resetsAt: null, estimated: false },
    { label: "monthly", usedPercent: 25, resetsAt: null, estimated: true },
  ]);
  assert.deepEqual(openCode.windows, [{ label: "rolling", usedPercent: 30, resetsAt: reset, estimated: false }]);
  assert.equal(opendesign.status, "unsupported");
  assert.equal(opendesign.workspace, "fixture-team");
});

test("one failing plan never hides the others", async () => {
  const status = async (answers, accounts = logins) => Object.values(await readUsage(accounts, "", serve(answers)))
    .map(reading => reading.status);
  assert.deepEqual(await status({ credits: 503 }), ["unavailable", "ready", "unsupported"]);
  assert.deepEqual(await status({ go: 401 }), ["ready", "login", "unsupported"]);
  assert.deepEqual(await status({ go: {} }), ["ready", "unavailable", "unsupported"]);
  assert.deepEqual(await status({}, { "opencode-go": logins["opencode-go"] }), ["login", "ready", "login"]);
});

test("Command Code stays with the selected organization", async () => {
  const seen = [];
  await readUsage(logins, "", serve({ whoami: { data: { org: { id: "a/b" } } } }, seen));
  assert.equal(seen.filter(url => url.endsWith("?orgId=a%2Fb")).length, 2);
  const { commandcode } = await readUsage(logins, "", serve({ whoami: { org: {}, user: { id: "me" } } }));
  assert.equal(commandcode.status, "unavailable");
});

test("Command Code keeps its windows without a summary, but not with a rejected key", async () => {
  const read = async summary => (await readUsage(logins, "", serve({ summary }))).commandcode;
  assert.deepEqual((await read(503)).windows.map(window => window.label), ["5h", "weekly"]);
  assert.equal((await read(401)).status, "login");
});

test("OpenCode Go drops bad percentages and ambiguous reset times", async () => {
  const usage = {
    rolling: { percent: 101 }, weekly: { percent: 5, resetsAt: "2030-01-03T03:10:00" }, monthly: { percent: 100, resetsAt: reset },
  };
  const { windows } = (await readUsage(logins, "", serve({ go: { usage } })))["opencode-go"];
  assert.deepEqual(windows.map(window => [window.label, window.resetsAt]), [["weekly", null], ["monthly", reset]]);
});

test("the connection digest follows the login and never shows the key", async () => {
  const digest = async key => (await readUsage({ opendesign: login(key) }, "")).opendesign.connection;
  assert.equal(await digest("od-key"), await digest("od-key"));
  assert.notEqual(await digest("od-key"), await digest("new-key"));
  assert.match(await digest("od-key"), /^[0-9a-f]{24}$/);
  assert.doesNotMatch(JSON.stringify(await readUsage(logins, "", serve({}))), /-key/);
});
