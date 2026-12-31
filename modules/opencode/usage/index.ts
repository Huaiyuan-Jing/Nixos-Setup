import { Plugin } from "@opencode/plugin";
import { Usage } from "./rpc.ts";
import { readProvider } from "./providers.mjs";

export default Plugin.define({
  id: Usage.id,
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
  },
});
