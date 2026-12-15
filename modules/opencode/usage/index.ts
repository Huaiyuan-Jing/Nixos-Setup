import { Plugin } from "@opencode/plugin";
import { Usage } from "./rpc.ts";
import { readProvider } from "./providers.mjs";
import { createUsageCache, planUsageTool, serverReaders } from "./tool.mjs";

export default Plugin.define({
  id: Usage.id,
  tui: true,
  async setup(context) {
    await context.rpc.register(Usage, {
      read: (input, request) => readProvider(
        (input as { provider: string }).provider, context.integration.connection, request.signal,
      ),
    });
    const usage = context.experimental?.usage;
    const cache = createUsageCache(serverReaders({
      connection: context.integration.connection,
      velaPath: "@vela@",
      limits: typeof usage?.limits === "function"
        ? (signal: AbortSignal) => usage.limits({ location: context.location }, { signal })
        : undefined,
    }));
    await context.tool.transform(editor => editor.add(planUsageTool({ cache })));
  },
});
