import { mkdirSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { ledger } from "./ledger.mjs";
import { classify } from "./router.mjs";

export function policy(directory) {
  const config = process.env.XDG_CONFIG_HOME || join(homedir(), ".config");
  try {
    const roots = JSON.parse(readFileSync(join(config, "opencode/routing.json"), "utf8"));
    const root = Object.keys(roots).filter(r => directory === r || directory.startsWith(r + "/"))
      .sort((a, b) => b.length - a.length)[0];
    if (root && ["shadow", "auto"].includes(roots[root])) return roots[root];
  } catch (error) {
    if (error.code !== "ENOENT") console.warn("Invalid opencode/routing.json");
  }
}

function openLedger() {
  const dir = join(process.env.XDG_STATE_HOME || join(homedir(), ".local/state"), "opencode/router");
  mkdirSync(dir, { recursive: true, mode: 0o700 });
  return ledger(join(dir, "usage.sqlite"));
}

export async function routing(ctx, cache, mode, store = openLedger()) {
  const controller = new AbortController();
  const { signal } = controller;
  const location = { directory: ctx.location.directory };
  let sampleAt = 0;
  async function sample() {
    const readings = await cache.read(signal);
    if (!signal.aborted) store.snapshot(readings, Date.now());
    return readings;
  }

  // No timer per project: sample only while model calls are happening.
  async function listen() {
    const types = ["session.step.started", "session.step.ended", "session.idle",
      "session.execution.succeeded", "session.execution.failed", "session.execution.interrupted"];
    for await (const event of ctx.event.subscribe({ signal, types })) {
      if (signal.aborted) return;
      if (event.location && event.location.directory !== location.directory) continue;
      try {
        store.event(event);
      } catch {
        console.warn("Router could not record a session event");
      }
      if (event.type.startsWith("session.step.") && Date.now() >= sampleAt) {
        sampleAt = Date.now() + 60_000;
        sample().catch(() => { if (!signal.aborted) console.warn("Router snapshot unavailable"); });
      }
    }
  }

  await ctx.tool.transform(editor => {
    editor.update("subagent", tool => {
      tool.description += "\nPrefix description with [scout] for simple lookup, [implement] for routine changes, " +
        "[debug], [review], [vision] for GUI, or [expert] for architecture, difficult or high-risk work. " +
        "Leave model unset unless explicitly requested. After verifying a finished task, call plan_feedback.";
    });
    editor.add({
      name: "plan_feedback",
      description: "Record independent acceptance of a completed child session. Use rework only for a quality failure, " +
        "not a new requirement, infrastructure failure or cancellation. Rework upgrades the next follow-up in auto mode.",
      input: { type: "object", properties: {
        sessionID: { type: "string" }, result: { type: "string", enum: ["accepted", "rework"] },
      }, required: ["sessionID", "result"], additionalProperties: false },
      options: { codemode: false },
      async execute({ sessionID, result }, context) {
        const ok = store.feedback(context.sessionID, sessionID, result === "accepted");
        return { content: ok ? "Recorded." : "No completed, unreviewed routed child for this parent." };
      },
    });
    editor.update("plan_usage", tool => {
      const report = tool.execute;
      tool.execute = async (input, context) => {
        const result = await report(input, context);
        const lines = store.recent(context.sessionID).map(r =>
          `${r.kind}: ${r.model} (suggested ${r.predicted ?? "none"}; ${!r.ended ? "running" :
            r.accepted == null ? "unrated" : r.accepted ? "accepted" : "rework"})`);
        const budgets = store.report(await sample(), Date.now());
        return { ...result, content: [result.content, `Router: ${mode}`, ...budgets, ...lines].join("\n") };
      };
    });
  });
  const key = e => `${e.sessionID}:${e.messageID}:${e.id}`;
  await ctx.tool.hook("execute.before", async e => {
    if (e.tool !== "subagent" || e.input.model || !["general", "explore"].includes(e.input.agent)) return;
    try {
      const [readings, { data: models }, parent] = await Promise.all([
        sample(), ctx.model.list({ location, types: ["chat"] }), ctx.session.get({ sessionID: e.sessionID }),
      ]);
      const model = store.reserve({
        call: key(e), parent: e.sessionID, child: e.input.sessionID, kind: classify(e.input),
        commander: parent.model?.providerID, inherited: parent.model ? `${parent.model.providerID}/${parent.model.id}` : "unknown",
        mode, readings, models, now: Date.now(),
      });
      if (model) e.input = { ...e.input, model };
    } catch (error) {
      if (mode !== "shadow") throw error;
      console.warn("Router shadow decision unavailable");
    }
  });
  await ctx.tool.hook("execute.after", e => {
    if (e.tool === "subagent") store.launched(key(e), e.result?.metadata?.sessionID);
  });
  listen().catch(() => { if (!signal.aborted) console.warn("Router event stream stopped"); });
  return () => {
    controller.abort();
    store.close();
  };
}
