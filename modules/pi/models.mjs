import { createHash, randomUUID } from "node:crypto";
import { mkdir, readFile, rename, rm, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import { discover, inventory } from "../opencode/opendesign/models.mjs";

const hour = 3600_000;
const cost = { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 }; // Plans bill in credits.
const compat = { supportsStore: false, supportsDeveloperRole: false };

// Reuse a list for 6 hours, or for 24 when the service is unreachable. `scope` ties it
// to one login: a cached list never carries over to another workspace or key. An empty
// answer withdraws the earlier list and is asked again at the next start.
export async function cached({ file, scope, load, offline = false, now = Date.now }) {
  const source = createHash("sha256").update(JSON.stringify(scope)).digest("hex");
  const saved = await readFile(file, "utf8").then(JSON.parse).catch(() => null);
  const age = saved?.source === source && Array.isArray(saved.models) ? now() - saved.time : NaN;
  const usable = limit => age >= 0 && age < limit * hour;
  if (usable(6)) return saved.models;
  let models;
  try {
    if (offline) throw new Error("offline");
    models = await load();
  } catch (error) {
    return error.confirmed?.length ? error.confirmed : usable(24) ? saved.models : [];
  }
  const tmp = `${file}.${randomUUID()}`;
  try {
    if (!models.length) await rm(file, { force: true });
    else {
      await mkdir(dirname(file), { recursive: true, mode: 0o700 });
      await writeFile(tmp, JSON.stringify({ source, time: now(), models }), { mode: 0o600 });
      await rename(tmp, file);
    }
  } catch {
    await rm(tmp, { force: true }).catch(() => {});
  }
  return models;
}

// OpenDesign describes each model itself, so a model no other catalog knows is still
// listed. `check` is the Vela preflight; only models it confirms for the plan remain.
// It answers null when Vela itself fails: show what was confirmed, but do not cache it.
export async function openDesignModels({ workspace, key, signal, check, request = fetch }) {
  const rows = new Map();
  for (const item of await inventory(workspace, key, signal, request)) {
    const { id, kind, enabled, context_length: contextWindow, max_completion_tokens: maxTokens } = item ?? {};
    const { input_modalities: input, output_modalities: output } = item?.architecture ?? {};
    if (typeof id !== "string" || !/^[a-zA-Z0-9][\w./-]{0,127}$/.test(id) || rows.has(id) ||
        enabled === false || kind !== "chat" || !(Number.isSafeInteger(contextWindow) && contextWindow > 0) ||
        !input?.includes("text") || !output?.includes("text")) continue;
    rows.set(id, {
      id, name: id, reasoning: item.supports_reasoning === true, cost,
      input: input.includes("image") ? ["text", "image"] : ["text"],
      contextWindow, maxTokens: maxTokens > 0 ? maxTokens : 32_000,
      compat: { ...compat, maxTokensField: "max_tokens" },
    });
  }
  let unanswered = false;
  const confirmed = await discover([...rows.values()], workspace, async id => {
    const answer = await check(id);
    unanswered ||= !answer;
    return answer;
  }, signal);
  if (unanswered || signal.aborted) throw Object.assign(new Error("OpenDesign coverage incomplete"), { confirmed });
  return confirmed;
}

// Command Code lists only IDs, context sizes and endpoints. `known` maps lowercase
// base names to Pi's own catalog entries, which supply the rest when they match.
export async function commandCodeModels({ baseUrl, key, signal, known, request = fetch }) {
  const response = await request(`${baseUrl}/models`, {
    headers: { Authorization: `Bearer ${key}` }, redirect: "error", signal,
  });
  if (response.status === 401 || response.status === 403) return [];
  if (!response.ok) throw new Error("Command Code models unavailable");
  const { data } = await response.json();
  return data.flatMap(({ id, name, context_length: contextWindow, supported_endpoints: endpoints }) => {
    const like = known.get(id.split("/").pop().toLowerCase());
    const api = endpoints?.includes("/chat/completions") ? { api: "openai-completions", compat }
      : endpoints?.includes("/messages") ? { api: "anthropic-messages", baseUrl: baseUrl.replace(/\/v1$/, "") }
      : null;
    // The API rejects requests without a session ID.
    return api ? [{
      ...api, id, name: name ?? id, cost, contextWindow, maxTokens: like?.maxTokens ?? 32_000,
      input: like?.input ?? ["text"], reasoning: like?.reasoning ?? false, thinkingLevelMap: like?.thinkingLevelMap,
      compat: { ...api.compat, sendSessionAffinityHeaders: true },
    }] : [];
  });
}
