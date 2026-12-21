import { Plugin } from "@opencode/plugin";
import { Usage } from "./rpc.ts";
import { readProvider } from "./providers.mjs";
import { createUsageCache, planUsageTool, serverReaders } from "./tool.mjs";
import { policy, routing } from "./routing.mjs";

export default Plugin.define({
  id: Usage.id,
  tui: true,
  async setup(context) {
    const connection = {
      ...context.integration.connection,
      async list(integrationID: string) {
        const { data } = await context.integration.get({ integrationID, location: context.location });
        return data.connections;
      },
    };
    await context.rpc.register(Usage, {
      read: (input, request) => readProvider(
        (input as { provider: string }).provider, connection, request.signal,
      ),
    });
    const usage = context.experimental?.usage;
    const cache = createUsageCache(serverReaders({
      connection,
      velaPath: "@vela@",
      limits: typeof usage?.limits === "function"
        ? (signal: AbortSignal) => usage.limits({ location: context.location }, { signal })
        : undefined,
    }));
    await context.tool.transform(editor => editor.add(planUsageTool({ cache })));
    const mode = policy(context.location.directory);
    if (mode) return routing(context, cache, mode);
  },
});
