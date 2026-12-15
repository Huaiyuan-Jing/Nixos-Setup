import { execFile } from "node:child_process";

const endpoint = "https://amr-link.open-design.ai/v1/models";

export async function inventory(workspace, key, signal, request = fetch) {
  const response = await request(endpoint, {
    headers: { Authorization: `Bearer ${key}`, "x-vela-workspace-id": workspace },
    redirect: "error",
    signal: AbortSignal.any([signal, AbortSignal.timeout(10_000)]),
  });
  if (response.status === 401 || response.status === 403) {
    console.warn(`OpenDesign discovery: HTTP ${response.status}; check the workspace and reconnect opendesign.`);
    return [];
  }
  if (!response.ok) throw new Error("OpenDesign inventory unavailable");
  const { data } = await response.json();
  if (!Array.isArray(data)) throw new Error("Invalid OpenDesign inventory");
  return data;
}

// Link's list can contain just IDs and cost labels. Use OpenCode's immutable
// catalog for capability hints, never copy another provider's routing or prices.
const catalogs = [
  "opencode-go", "opencode", "deepseek", "zai", "moonshotai", "minimax",
  "openai", "anthropic", "google", "xai", "alibaba", "xiaomi", "openrouter",
];
const flash = "deepseek-v4.1-flash";

export function candidates(data, editor) {
  const result = new Map();
  for (const item of data) {
    const id = item?.id;
    if (typeof id !== "string" || !/^[a-zA-Z0-9][\w./-]{0,127}$/.test(id) ||
        item.enabled === false || result.has(id)) continue;
    const variant = id === `${flash}-1214` || id === `${flash}-eco`;
    let source;
    for (const provider of catalogs) {
      const models = editor.get(provider)?.models;
      source = models?.get(id) ?? (variant ? models?.get(flash) : undefined);
      if (source) break;
    }
    const caps = item.capabilities ?? source?.capabilities;
    const limit = item.limit ?? source?.limit;
    if ((item.type && !["chat", "llm"].includes(item.type)) ||
        caps?.tools !== true || !Array.isArray(caps.input) || !caps.input.includes("text") ||
        !Array.isArray(caps.output) || !caps.output.includes("text") ||
        !Number.isSafeInteger(limit?.context) || limit.context <= 0) continue;
    const name = id === flash ? "DeepSeek V4.1 Flash Standard" :
      id === `${flash}-eco` ? "DeepSeek V4.1 Flash Eco" :
      id === `${flash}-1214` ? "DeepSeek V4.1 Flash 1214" : source?.name ?? id;
    result.set(id, {
      id, name,
      capabilities: { tools: true, input: caps.input.includes("image") ? ["text", "image"] : ["text"], output: ["text"] },
      limit: { context: limit.context, output: Number.isSafeInteger(limit.output) && limit.output > 0
        ? limit.output : Math.min(limit.context, 32_000) },
    });
  }
  return [...result.values()];
}

export function eligible(check, workspace, id) {
  const plan = check?.codingPlan;
  return check?.schemaVersion === 1 && check.workspaceId === workspace && check.modelId === id &&
    plan?.workspaceId === workspace && ["plus", "team_plus"].includes(plan.tier) &&
    plan.eligible === true && check.modelCovered === true &&
    check.funding === "coding_plan" && check.fundingCheck === "available";
}

export function preflight(vela, workspace, id, signal) {
  return new Promise(resolve => {
    execFile(vela, ["billing", "preflight", "--workspace-id", workspace, "--model", id, "--format", "json"],
      { signal, timeout: 10_000, maxBuffer: 256 * 1024, killSignal: "SIGKILL" },
      (error, stdout) => {
        if (error) return resolve(null);
        try { resolve(JSON.parse(stdout)); } catch { resolve(null); }
      });
  });
}

export async function discover(rows, workspace, check, signal) {
  const approved = new Set();
  const pending = rows.values();
  async function worker() {
    for (const { id } of pending) {
      if (signal?.aborted) return;
      if (eligible(await check(id), workspace, id)) approved.add(id);
    }
  }
  await Promise.all(Array.from({ length: 3 }, worker));
  return rows.filter(row => approved.has(row.id));
}
