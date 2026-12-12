import { Plugin } from "@opencode/plugin";
import { Usage } from "./rpc.ts";
import { readProvider } from "./providers.mjs";

export default Plugin.define({
  id: Usage.id,
  tui: true,
  async setup(context) {
    await context.rpc.register(Usage, {
      read: (input, request) => readProvider(
        (input as { provider: string }).provider, context.integration.connection, request.signal,
      ),
    });
  },
});
