import { Model, Plugin } from "@opencode/plugin";
import { workspace } from "../usage/opendesign.mjs";
import { candidates, discover, inventory, preflight } from "./models.mjs";
import { createSync } from "./cache.mjs";

const id = "opendesign";

export default Plugin.define({
  id: "opendesign-discovery",
  async setup(ctx) {
    const connections = ctx.integration.connection;
    const active = async () => {
      const team = await workspace();
      // 2.5 resolves configured env connections but active() only reports a
      // saved login during early startup. Prefer the selected native login.
      const connection = await connections.active(id) ??
        (process.env.OPENDESIGN_API_KEY ? { type: "env" as const, name: "OPENDESIGN_API_KEY" } : undefined);
      if (!team || !connection || connection.status?.status === "needs_auth") return null;
      const value = await connections.resolve(connection);
      if (value?.type !== "key" || !value.key) return null;
      return { workspace: team, connection, key: value.key };
    };

    let source;
    let catalog = new Map();
    await ctx.provider.transform(editor => {
      catalog = new Map(editor.list().map(row => [row.provider.id, row]));
      if (!source) return;
      // Config-defined providers are applied *after* this transform in 2.5.
      // Bind the source to its connection so switching logins hides it at once.
      editor.add({
        info: {
          id, integrationID: id, name: "OpenDesign GO Plus", activation: "auto",
          package: "@opencode/ai/providers/openai-compatible",
          headers: { "x-vela-workspace-id": source.workspace },
        },
        sourceConnection: source.connection,
        models: source.models,
      });
    });

    const sync = createSync({
      active,
      async load(account, signal) {
        const rows = await inventory(account.workspace, account.key, signal);
        if (!rows.length) return [];
        if (!catalog.size) await ctx.provider.list();
        return discover(candidates(rows, catalog), account.workspace,
          model => preflight("@vela@", account.workspace, model, signal), signal);
      },
      async publish(account, rows) {
        if (!source && !rows.length) return;
        if (!catalog.size) await ctx.provider.list();
        const models = candidates(rows, catalog).map(row => ({
          ...Model.Info.default(id, row.id), ...row,
        }));
        source = models.length ? {
          connection: account.connection, workspace: account.workspace, models,
        } : undefined;
        await ctx.provider.reload();
      },
    });

    // Short-lived ACP clients such as Orca only read the opening model list.
    // Wait for local approvals, then recheck coverage in the background.
    await sync.restore().catch(() => {
      console.warn("OpenDesign: could not restore cached models, refreshing in the background.");
    });
    const tick = () => sync.tick().catch(() => {});
    void tick();
    const timer = setInterval(tick, 60_000);
    timer.unref();
    return () => {
      clearInterval(timer);
      sync.stop();
    };
  },
});
