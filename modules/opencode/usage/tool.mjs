import { claudeReader } from "./claude.mjs";
import { openDesignReader } from "./opendesign.mjs";
import { goUsage, readProvider } from "./providers.mjs";
import { formatReport } from "./report.mjs";

export function serverReaders({ connection, limits, velaPath }) {
  const native = id => signal => readProvider(id, connection, signal);
  return {
    openai: native("openai"),
    "claude-agent": claudeReader(),
    opendesign: openDesignReader(velaPath),
    "opencode-go": async signal => {
      let response;
      try {
        response = await limits?.(signal);
      } catch {
        // Console may be unavailable even with a working standalone GO key.
      }
      signal.throwIfAborted();
      const go = response?.data?.go ?? response?.go;
      return go ? goUsage(go) : readProvider("opencode-go", connection, signal);
    },
    commandcode: native("commandcode"),
    deepseek: native("deepseek"),
  };
}

async function boundedRead(reader, timeoutMs) {
  const controller = new AbortController();
  let timer;
  // Also settle the wait if a provider ignores cancellation.
  const timeout = new Promise(resolve => {
    timer = setTimeout(() => {
      controller.abort();
      resolve({ status: "unavailable" });
    }, timeoutMs);
  });
  try {
    return await Promise.race([reader(controller.signal), timeout]);
  } catch {
    return { status: "unavailable" };
  } finally {
    clearTimeout(timer);
  }
}

export function createUsageCache(readers, { ttlMs = 60_000, timeoutMs = 15_000, now = Date.now } = {}) {
  const providers = Object.entries(readers).map(([id, reader]) => {
    let pending, reading, expiresAt;
    return async () => {
      if (now() < expiresAt) return [id, reading];
      pending ??= boundedRead(reader, timeoutMs).then(result => {
        reading = result;
        expiresAt = now() + ttlMs;
        pending = undefined;
        return [id, result];
      });
      return pending;
    };
  });
  return {
    async read(signal) {
      // Only cancel this caller's wait; other sessions may share the requests.
      signal.throwIfAborted();
      let abort;
      const cancelled = new Promise((_, reject) => {
        abort = () => reject(signal.reason);
        signal.addEventListener("abort", abort, { once: true });
      });
      try {
        const all = Promise.all(providers.map(read => read()));
        return Object.fromEntries(await Promise.race([all, cancelled]));
      } finally {
        signal.removeEventListener("abort", abort);
      }
    },
  };
}

export function planUsageTool({ cache, now = Date.now, timeZone }) {
  return {
    name: "plan_usage",
    description: "Report the current usage of the user's model plans. For each connected provider, keyed by its OpenCode provider ID (the providerID in a subagent model such as openai/<model>), it lists the share used of each limit window and when it resets, or the remaining balance of pay-as-you-go accounts. Call it before choosing a model for a subagent. Readings refresh at most once per minute.",
    input: { type: "object", properties: {}, additionalProperties: false },
    options: { codemode: false },
    async execute(_input, context) {
      return { content: formatReport(await cache.read(context.signal), now(), timeZone) };
    },
  };
}
