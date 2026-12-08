/** @jsxImportSource @opentui/solid */
import { Plugin } from "@opencode/plugin/tui";
import { createSignal, For, Show } from "solid-js";
import { credentialsPath, fetchUsage, formatWindow, readCredentials, visibleUsage } from "./usage.mjs";

const refreshInterval = 60_000;
type Usage = { windows: { label: string; usedPercent: number; resetsAt: number | null }[] };
type State = {
  status: "loading" | "ready" | "login" | "unavailable";
  plan: string | null;
  last: { usage: Usage; cached: boolean } | null;
};

export default Plugin.define({
  id: "claude-usage",
  setup(context) {
    const [state, setState] = createSignal<State>({ status: "loading", plan: null, last: null });
    const [now, setNow] = createSignal(Date.now());
    let disposed = false;
    let timer: ReturnType<typeof setTimeout> | undefined;
    let active: AbortController | undefined;

    // Keeps the last good reading, marked cached, when a refresh fails.
    const keep = (status: State["status"], plan: string | null) => {
      const previous = state().last;
      setState({ status, plan: plan ?? state().plan, last: previous ? { ...previous, cached: true } : null });
    };

    async function tick() {
      const controller = new AbortController();
      active = controller;
      try {
        const credentials = await readCredentials(credentialsPath());
        if (disposed) return;
        setNow(Date.now());
        // Never refresh the token here: Claude Code owns its login.
        if (!credentials || (credentials.expiresAt !== null && credentials.expiresAt <= Date.now())) {
          keep("login", credentials?.plan ?? null);
          return;
        }
        const result = await fetchUsage(credentials.token, controller.signal);
        if (disposed) return;
        setNow(Date.now());
        if (result.status === "ok") setState({ status: "ready", plan: credentials.plan, last: { usage: result.usage, cached: false } });
        else keep(result.status === "auth" ? "login" : "unavailable", credentials.plan);
      } finally {
        active = undefined;
        if (!disposed) timer = setTimeout(() => void tick(), refreshInterval);
      }
    }

    const removeSlot = context.ui.slot({
      append: "sidebar.content",
      render: () => {
        const text = () => context.theme.text;
        const rows = () => {
          const usage = visibleUsage(state().last, now());
          return usage ? usage.windows.map((window) => formatWindow(window, now())) : null;
        };
        const status = () => {
          switch (state().status) {
            case "loading": return "loading...";
            case "login": return "Login expired";
            default: return "Usage unavailable";
          }
        };
        return (
          <box flexDirection="column">
            <text fg={text().base}>
              <b>Claude</b>
              <Show when={state().plan}>
                <span style={{ fg: text().muted }}> [{state().plan}]</span>
              </Show>
              <Show when={rows() && state().last?.cached}>
                <span style={{ fg: text().feedback.warning.base }}> cached</span>
              </Show>
            </text>
            <Show when={rows()} fallback={<text fg={text().muted}>{"  "}{status()}</text>}>
              {(meters) => (
                <For each={meters()}>
                  {(meter) => (
                    <box flexDirection="column">
                      <text>
                        {"  "}<b>{meter.label}</b><span style={{ fg: text().muted }}>{meter.reset}</span>
                      </text>
                      <text fg={text().feedback[meter.tone].base}>
                        {"  "}{meter.bar} {meter.percent}
                      </text>
                    </box>
                  )}
                </For>
              )}
            </Show>
          </box>
        );
      },
    });
    void tick();
    return () => {
      disposed = true;
      active?.abort();
      clearTimeout(timer);
      return removeSlot();
    };
  },
});
