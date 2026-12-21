import { budget, calibrate, choose, hour, windows } from "./router.mjs";

const Database = globalThis.Bun
  ? (await import("bun:sqlite")).Database
  : (await import("node:sqlite")).DatabaseSync;

// All locations on this server use the same file. Never hold a write lock
// across an await (in particular, model discovery or a provider request).
export function ledger(path) {
  const db = new Database(path);
  const statements = new Map();
  const query = sql => {
    if (!statements.has(sql)) statements.set(sql, db.prepare(sql));
    return statements.get(sql);
  };
  const run = (sql, ...args) => query(sql).run(...args);
  const all = (sql, ...args) => query(sql).all(...args);
  db.exec(`
    PRAGMA busy_timeout=3000;
    PRAGMA journal_mode=WAL;
    CREATE TABLE IF NOT EXISTS steps (
      id TEXT PRIMARY KEY, session TEXT, model TEXT, variant TEXT, started INTEGER,
      ended INTEGER, input INTEGER, output INTEGER, reasoning INTEGER, hit INTEGER, written INTEGER,
      tokens INTEGER GENERATED ALWAYS AS (input+output+reasoning+hit+written));
    CREATE INDEX IF NOT EXISTS by_time ON steps(ended);
    CREATE INDEX IF NOT EXISTS by_session ON steps(session, started);
    CREATE TABLE IF NOT EXISTS snapshots (
      provider TEXT, label TEXT, plan TEXT, at INTEGER, used REAL, reset INTEGER,
      PRIMARY KEY(provider,label,at));
    CREATE TABLE IF NOT EXISTS routes (
      call TEXT PRIMARY KEY, parent TEXT, child TEXT, kind TEXT, model TEXT, predicted TEXT,
      reserve TEXT, started INTEGER, touched INTEGER, ended INTEGER, accepted INTEGER);
    CREATE INDEX IF NOT EXISTS by_child ON routes(child,ended);
  `);
  const cutoff = Date.now() - 28 * 24 * hour;
  run("DELETE FROM snapshots WHERE at < ?", cutoff);
  run("DELETE FROM steps WHERE started < ?", cutoff);
  run("DELETE FROM routes WHERE touched < ?", cutoff);

  function observations(provider, label, now) {
    const points = all(`SELECT * FROM snapshots WHERE provider=? AND label=? AND at>=?
      ORDER BY at DESC LIMIT 14400`, provider, label, now - 14 * 24 * hour).reverse();
    const rows = [];
    let base, recent;
    for (const point of points) {
      if (point.plan !== points.at(-1).plan) continue;
      if (!base || point.reset !== base.reset ||
          point.used < base.used || point.at - base.at > 12 * hour) {
        base = point;
        recent = undefined;
      }
      if (point.at >= now - 6 * hour) recent ??= point;
      // Merge flat/rounded readings. Do not attribute a reset or a saturated
      // window to the last request.
      const delta = point.used - base.used;
      if (delta < 1 || point.at - base.at < hour / 6 || point.used >= 100) continue;
      const usage = new Map(all(`SELECT model, sum(tokens)/100000.0 AS units FROM steps
        WHERE ended>? AND ended<=? AND model LIKE ? AND tokens>0 GROUP BY model`,
        base.at, point.at, provider + "/%").map(row => [row.model, row.units]));
      if (usage.size) rows.push({ usage, delta });
      base = point;
    }
    const last = points.at(-1);
    const elapsed = recent && (last.at - recent.at) / hour;
    const burn = elapsed >= .5 ? (last.used - recent.used) / elapsed : null;
    const held = all(`SELECT reserve FROM routes WHERE model LIKE ? AND ended IS NULL AND
      touched > ? AND (child IS NOT NULL OR started > ?)`, provider + "/%", now - 6 * hour, now - hour / 12)
      .reduce((sum, row) => sum + (JSON.parse(row.reserve)[label] ?? 0), 0);
    return { held, burn, rates: calibrate(rows.slice(-80)) };
  }

  function tasks(kind, id) {
    const results = all(`SELECT accepted, (SELECT sum(tokens) FROM steps WHERE session=child
      AND started>=routes.started AND ended<=routes.ended AND model=routes.model) AS size
      FROM routes WHERE kind=? AND model=? AND child IS NOT NULL AND ended IS NOT NULL
      ORDER BY started DESC LIMIT 80`, kind, id);
    return {
      sizes: results.map(r => r.size).filter(n => n > 0).sort((a, b) => a - b),
      outcomes: results.map(r => r.accepted).filter(n => n != null),
    };
  }

  return {
    close: () => db.close(),
    tasks,
    observations,
    report(readings, now) {
      const lines = [];
      for (const [id, reading] of Object.entries(readings)) {
        const week = windows(reading).find(w => w.label === "weekly");
        if (!week) continue;
        const stats = observations(id, "weekly", now);
        const { pace } = budget(week, stats, now);
        const burn = stats.burn?.toFixed(2) ?? "unknown";
        lines.push(`${id}: weekly budget ${pace.toFixed(2)}%/h, recent ${burn}, held ${stats.held.toFixed(2)}%, calibrated models ${stats.rates.size}`);
      }
      return lines;
    },
    snapshot(readings, now) {
      for (const [provider, reading] of Object.entries(readings)) {
        for (const w of windows(reading)) {
          run(`INSERT OR IGNORE INTO snapshots SELECT ?,?,?,?,?,? WHERE NOT EXISTS
            (SELECT 1 FROM snapshots WHERE provider=? AND label=? AND at>?)`,
          provider, w.label, reading.plan ?? "", now, w.usedPercent, w.resetsAt ?? null,
          provider, w.label, now - 55_000);
        }
      }
    },
    event({ type, data, created }) {
      const { sessionID, assistantMessageID, model, tokens } = data;
      if (type === "session.step.started") {
        run(`INSERT OR IGNORE INTO steps(id,session,model,variant,started) VALUES(?,?,?,?,?)`,
          assistantMessageID, sessionID, `${model.providerID}/${model.id}`, model.variant ?? "", data.started);
        run("UPDATE routes SET touched=? WHERE child=? AND ended IS NULL", created, sessionID);
      } else if (type === "session.step.ended") {
        run(`UPDATE steps SET ended=?,input=?,output=?,reasoning=?,hit=?,written=? WHERE id=?`,
          created, tokens.input, tokens.output, tokens.reasoning, tokens.cache.read, tokens.cache.write, assistantMessageID);
      } else if (type === "session.idle" || type === "session.execution.succeeded" ||
          type === "session.execution.failed" || (type === "session.execution.interrupted" && data.reason === "user")) {
        run("UPDATE routes SET ended=? WHERE child=? AND ended IS NULL AND started<=?", created, sessionID, created);
      }
    },
    reserve({ call, parent, child, kind, commander, readings, models, now, mode, inherited }) {
      db.exec("BEGIN IMMEDIATE");
      try {
        const [prev] = child ? all(`SELECT * FROM routes WHERE parent=? AND child=? ORDER BY started DESC LIMIT 1`, parent, child) : [];
        if (child && (!prev || !prev.ended)) return;
        const cache = new Map();
        const history = { tasks, window(provider, label) {
          const key = `${provider}:${label}`;
          if (!cache.has(key)) cache.set(key, observations(provider, label, now));
          return cache.get(key);
        } };
        const request = { kind: prev?.kind ?? kind, commander, readings, models, now, history,
          upgrade: prev?.accepted === 0 ? prev.model : undefined };
        const predicted = choose(request);
        const selected = mode === "shadow" ? { id: prev?.model ?? inherited, reserve: {} } : predicted;
        if (!selected) throw new Error("No eligible subscription within budget. Report the constraint; do not retry or select an API key.");
        run(`INSERT INTO routes(call,parent,kind,model,predicted,reserve,started,touched) VALUES(?,?,?,?,?,?,?,?)`,
          call, parent, request.kind, selected.id, predicted?.id ?? null, JSON.stringify(selected.reserve), now, now);
        db.exec("COMMIT");
        if (mode !== "shadow") return selected.id + selected.variant;
      } finally {
        if (db.isTransaction || db.inTransaction) db.exec("ROLLBACK");
      }
    },
    launched(call, child) {
      if (child) run("UPDATE routes SET child=? WHERE call=?", child, call);
      else run("DELETE FROM routes WHERE call=? AND child IS NULL", call);
    },
    feedback(parent, child, accepted) {
      return run(`UPDATE routes SET accepted=? WHERE call=(SELECT call FROM routes
        WHERE parent=? AND child=? ORDER BY started DESC LIMIT 1) AND ended IS NOT NULL AND accepted IS NULL`,
      Number(accepted), parent, child).changes === 1;
    },
    recent(parent) {
      return all(`SELECT kind,model,predicted,accepted,ended FROM routes WHERE parent=? ORDER BY started DESC LIMIT 5`, parent);
    },
  };
}
