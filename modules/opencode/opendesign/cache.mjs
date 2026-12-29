import { createHash, randomUUID } from "node:crypto";
import { mkdir, readFile, rename, rm, writeFile } from "node:fs/promises";
import { homedir, hostname } from "node:os";
import { join } from "node:path";

const hour = 3600_000;
const refreshInterval = 6 * hour;
const offlineLimit = 24 * hour;
const cacheRoot = join(process.env.XDG_CACHE_HOME || join(homedir(), ".cache"),
  "opencode", "opendesign-models");

function scope(account) {
  if (!account) return "";
  const { connection, workspace, key } = account;
  return createHash("sha256").update(JSON.stringify([
    hostname(), workspace, connection.type, connection.id ?? connection.name, key,
  ])).digest("hex");
}

async function store(file, value) {
  const tmp = `${file}.${randomUUID()}`;
  try {
    await writeFile(tmp, JSON.stringify(value), { mode: 0o600, flag: "wx" });
    await rename(tmp, file);
  } finally {
    await rm(tmp, { force: true });
  }
}

// Cache IDs only: never persist the connection, raw API payload, or model
// overrides. A cached ID must still pass the current catalog's capability filter.
export function createSync({ active, load, publish, root = cacheRoot, now = Date.now }) {
  let current = "";
  let next = 0;
  let pending;
  let stopped = false;
  let expiryTimer;

  async function clear() {
    clearTimeout(expiryTimer);
    pending?.abort();
    pending = undefined;
    current = "";
    next = 0;
    await publish(null, []);
  }

  async function refresh({ cacheOnly }) {
    if (stopped) return;
    const account = await active().catch(() => null);
    const id = scope(account);
    if (stopped) return;
    if (id !== current) {
      await clear();
      current = id;
    }
    if (!account || pending || now() < next || stopped) return;
    const controller = new AbortController();
    pending = controller;
    const file = join(root, `${id}.json`);
    try {
      let rows;
      let expires;
      if (!cacheOnly) {
        try {
          rows = await load(account, controller.signal);
        } catch {
          // A failed request can use older approvals. An empty response revokes them.
        }
      }
      if (!rows) {
        const saved = await readFile(file, "utf8").then(JSON.parse).catch(() => null);
        const age = now() - saved?.time;
        const limit = cacheOnly ? refreshInterval : offlineLimit;
        if (Number.isFinite(saved?.time) && age >= 0 && age < limit && Array.isArray(saved.ids)) {
          rows = saved.ids.map(id => ({ id }));
          expires = saved.time + offlineLimit;
        }
        if (cacheOnly && !rows) return;
      }
      if (controller.signal.aborted) return;
      const latest = await active().catch(() => null);
      if (pending !== controller || controller.signal.aborted) return;
      if (scope(latest) !== id) return clear();
      const verified = now();
      if (rows && !expires) {
        if (rows.length) {
          await mkdir(root, { mode: 0o700, recursive: true })
            .then(() => store(file, { time: verified, ids: rows.map(row => row.id) }))
            .catch(() => {});
        } else {
          await rm(file, { force: true }).catch(() => {});
        }
      }
      if (controller.signal.aborted) return;
      // The deadline belongs to the visible inventory, not the next request:
      // a refresh can still be waiting on Link or billing when the IDs expire.
      clearTimeout(expiryTimer);
      const deadline = expires ?? verified + offlineLimit;
      const remaining = deadline - now();
      if (remaining <= 0) rows = undefined;
      if (rows?.length) {
        expiryTimer = setTimeout(() => {
          if (!stopped && current === id) void publish(null, []).catch(() => {});
        }, remaining);
        expiryTimer.unref();
      }
      await publish(account, rows ?? []);
      if (cacheOnly || pending !== controller || controller.signal.aborted) return;
      next = Math.min(now() + (rows && !expires ? refreshInterval : 5 * 60_000), expires ?? Infinity);
    } finally {
      if (pending === controller) pending = undefined;
    }
  }

  return {
    restore: () => refresh({ cacheOnly: true }),
    tick: () => refresh({ cacheOnly: false }),
    stop() {
      stopped = true;
      clearTimeout(expiryTimer);
      pending?.abort();
    },
  };
}
