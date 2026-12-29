import assert from "node:assert/strict";
import test from "node:test";
import { mkdtemp, readFile, readdir, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createSync } from "./cache.mjs";

const hour = 3600_000;
const account = { workspace: "team", connection: { type: "credential", id: "a" }, key: "fixture-key" };
const rows = [{ id: "model" }];

async function fixture(t, root) {
  if (!root) {
    root = await mkdtemp(join(tmpdir(), "od-discovery-"));
    t.after(() => rm(root, { recursive: true, force: true }));
  }
  const state = { account, time: hour, calls: 0, rows: [], root, load: async () => rows };
  const sync = createSync({
    root, now: () => state.time, active: async () => state.account,
    load: (_, signal) => { state.calls++; return state.load(signal); },
    publish: async (user, models) => { state.rows = models; await state.onPublish?.(user); },
  });
  t.after(sync.stop);
  return Object.assign(state, sync);
}

test("startup restores only verified IDs before the first remote refresh", async t => {
  const first = await fixture(t);
  first.load = async () => [{ id: "model", name: "not persisted" }];
  await first.tick();
  first.stop();

  const s = await fixture(t, first.root);
  s.time += hour;
  await s.restore();
  assert.equal(s.calls, 0);
  assert.deepEqual(s.rows, rows);
  s.load = async () => [];
  await s.tick();
  assert.equal(s.calls, 1);
  assert.deepEqual(s.rows, []);
  assert.deepEqual(await readdir(s.root), []);
});

test("startup never shares approval across workspaces, logins or keys", async t => {
  const first = await fixture(t);
  await first.tick();
  for (const user of [
    null, { ...account, workspace: "other" }, { ...account, key: "rotated" },
    { ...account, connection: { ...account.connection, id: "b" } },
  ]) {
    const s = await fixture(t, first.root);
    s.account = user;
    await s.restore();
    assert.deepEqual(s.rows, []);
    assert.equal(s.calls, 0);
  }
});

test("restoring models cannot extend their deadline while a refresh is pending", async t => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const first = await fixture(t);
  await first.tick();
  first.stop();
  const s = await fixture(t, first.root);
  s.time += 5 * hour;
  await s.restore();
  const started = Promise.withResolvers();
  const response = Promise.withResolvers();
  s.load = () => { started.resolve(); return response.promise; };
  const request = s.tick();
  await started.promise;
  assert.deepEqual(s.rows, rows);
  s.time += 19 * hour;
  t.mock.timers.tick(19 * hour);
  assert.deepEqual(s.rows, []);
  response.reject(new Error("offline"));
  await request;
  assert.deepEqual(s.rows, []);
});

test("startup ignores missing, corrupt, future and stale cache entries", async t => {
  const s = await fixture(t);
  await s.restore();
  assert.deepEqual(s.rows, []);
  assert.equal(s.calls, 0);
  await s.tick();
  const [file] = await readdir(s.root);
  for (const age of [-1, 6 * hour, 24 * hour]) {
    const fresh = await fixture(t, s.root);
    fresh.time += age;
    await fresh.restore();
    assert.deepEqual(fresh.rows, []);
    assert.equal(fresh.calls, 0);
    fresh.load = async () => { throw new Error("offline"); };
    await fresh.tick();
    assert.deepEqual(fresh.rows, age === 6 * hour ? rows : []);
  }
  await writeFile(join(s.root, file), "{");
  const fresh = await fixture(t, s.root);
  await fresh.restore();
  assert.deepEqual(fresh.rows, []);
  assert.equal(fresh.calls, 0);
});

test("refresh every six hours; transient failures cannot extend 24h expiry", async t => {
  const s = await fixture(t);
  await s.tick();
  assert.deepEqual(s.rows, rows);
  const [file] = await readdir(s.root);
  const text = await readFile(join(s.root, file), "utf8");
  assert.ok(!text.includes(account.key));
  s.time += hour;
  await s.tick();
  assert.equal(s.calls, 1);
  s.load = async () => { throw new Error("offline"); };
  s.time += 5 * hour;
  await s.tick();
  assert.equal(s.calls, 2);
  assert.deepEqual(s.rows, rows);
  s.time += 18 * hour;
  await s.tick();
  assert.deepEqual(s.rows, []);
});

test("authoritative empty results revoke the cache and logout clears live rows", async t => {
  const s = await fixture(t);
  await s.tick();
  s.load = async () => [];
  s.time += 6 * hour;
  await s.tick();
  assert.deepEqual(s.rows, []);
  s.load = async () => { throw new Error("network"); };
  s.time += 6 * hour;
  await s.tick();
  assert.deepEqual(s.rows, []);
  s.load = async () => rows;
  s.time += 6 * hour;
  await s.tick();
  s.account = null;
  await s.tick();
  assert.deepEqual(s.rows, []);
});

test("switching workspace during refresh discards the late result; disposal aborts work", async t => {
  const s = await fixture(t);
  s.load = async () => {
    s.account = { ...account, workspace: "other" };
    return rows;
  };
  await s.tick();
  assert.deepEqual(s.rows, []);
  s.load = async signal => {
    s.stop();
    assert.ok(signal.aborted);
    return rows;
  };
  await s.tick();
  assert.deepEqual(s.rows, []);
  assert.equal(s.calls, 2);
});

test("a different connection cannot reuse the previous account's cache", async t => {
  const s = await fixture(t);
  await s.tick();
  s.account = { ...account, connection: { type: "credential", id: "b" } };
  s.load = async () => { throw new Error("offline"); };
  await s.tick();
  assert.deepEqual(s.rows, []);
});

test("a rejected connection lookup cannot leave old models published", async t => {
  const s = await fixture(t);
  await s.tick();
  s.account = Promise.reject(new Error("signed out"));
  await s.tick();
  assert.deepEqual(s.rows, []);
});

test("connection changes mid-refresh invalidate already visible results", async t => {
  const s = await fixture(t);
  await s.tick();
  s.time += 6 * hour;
  s.load = async () => { s.account = null; return rows; };
  await s.tick();
  assert.deepEqual(s.rows, []);
});

test("deadline removes cached models even during a hanging refresh", async t => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const s = await fixture(t);
  await s.tick();
  s.time += 6 * hour;
  t.mock.timers.tick(6 * hour);
  s.load = async () => { throw new Error("offline"); };
  await s.tick();
  const started = Promise.withResolvers();
  const response = Promise.withResolvers();
  s.load = () => { started.resolve(); return response.promise; };
  s.time += hour;
  t.mock.timers.tick(hour);
  const request = s.tick();
  await started.promise;
  assert.deepEqual(s.rows, rows);
  s.time += 17 * hour;
  t.mock.timers.tick(17 * hour);
  assert.deepEqual(s.rows, []);
  response.resolve(rows);
  await request;
  assert.deepEqual(s.rows, rows);
});

test("late publish from another workspace cannot postpone the new retry", async t => {
  const s = await fixture(t);
  const entered = Promise.withResolvers();
  const release = Promise.withResolvers();
  s.onPublish = user => {
    if (user === account) { entered.resolve(); return release.promise; }
  };
  const old = s.tick();
  await entered.promise;
  s.account = { ...account, workspace: "new" };
  s.load = async () => { throw new Error("offline"); };
  await s.tick();
  release.resolve();
  await old;
  s.time += 5 * 60_000;
  s.load = async () => rows;
  await s.tick();
  assert.deepEqual(s.rows, rows);
});
