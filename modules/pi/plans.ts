import { homedir } from "node:os";
import { join } from "node:path";
import { type ExtensionAPI, readStoredCredential } from "@earendil-works/pi-coding-agent";
import { getBuiltinModels, getBuiltinProviders } from "@earendil-works/pi-ai/providers/all";
import { preflight } from "../opencode/opendesign/models.mjs";
import { workspace } from "../opencode/usage/opendesign.mjs";
import { cached, commandCodeModels, openDesignModels } from "./models.mjs";

// Pi waits for this factory, so `pi --list-models` and `--model` see the lists. It is the
// documented place for discovery at startup; `refreshModels` gets no network there.
export default async function (pi: ExtensionAPI) {
  const models = (id: string, scope: string, load: (key: string, signal: AbortSignal) => Promise<any[]>) => {
    const login = readStoredCredential(id);
    if (login?.type !== "api_key" || !login.key) return [];
    const { key } = login;
    return cached({
      file: join(process.env.XDG_CACHE_HOME || join(homedir(), ".cache"), "pi-plans", `${id}.json`),
      scope: [scope, key], offline: process.env.PI_OFFLINE !== undefined || process.argv.includes("--offline"),
      load: () => load(key, AbortSignal.timeout(12_000)),
    });
  };

  const team = await workspace();
  const commandCode = "https://api.commandcode.ai/provider/v1";
  const [openDesign, command] = await Promise.all([
    team ? models("opendesign", team, (key, signal) => openDesignModels({
      workspace: team, key, signal, check: (id: string) => preflight("vela", team, id, signal),
    })) : [],
    models("commandcode", "", (key, signal) => commandCodeModels({
      baseUrl: commandCode, key, signal,
      // The last match wins, so prefer OpenCode Go's descriptions.
      known: new Map([...getBuiltinProviders(), "opencode-go" as const]
        .flatMap(provider => getBuiltinModels(provider) as any[])
        .map(model => [model.id.split("/").pop().toLowerCase(), model])),
    })),
  ]);
  if (team) pi.registerProvider("opendesign", {
    name: "OpenDesign GO Plus", api: "openai-completions", baseUrl: "https://amr-link.open-design.ai/v1",
    headers: { "x-vela-workspace-id": team }, models: openDesign,
  });
  pi.registerProvider("commandcode", {
    name: "Command Code", api: "openai-completions", baseUrl: commandCode, models: command,
  });
}
