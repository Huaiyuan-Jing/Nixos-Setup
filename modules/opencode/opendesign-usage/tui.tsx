/** @jsxImportSource @opentui/solid */
import { constants } from "node:fs";
import { open } from "node:fs/promises";
import { homedir } from "node:os";
import { isAbsolute, join } from "node:path";
import { Plugin } from "@opencode/plugin/tui";
import { createSignal, Show } from "solid-js";
import { formatQuota, isWorkspaceID, readQuota, visibleQuota } from "./quota.mjs";

const velaPath = "@vela@";
const refreshInterval = 60_000;
const selectionInterval = 1_000;
const xdgConfig = process.env.XDG_CONFIG_HOME;
const configPath = join(xdgConfig && isAbsolute(xdgConfig) ? xdgConfig : join(homedir(), ".config"), "opencode", "opendesign-workspace");
type Quota = NonNullable<Awaited<ReturnType<typeof readQuota>>>;
type State = {
  workspaceID: string;
  status: "loading" | "setup" | "ready" | "unavailable";
  last: { workspaceID: string; quota: Quota; cached: boolean } | null;
};

async function workspace(): Promise<string> {
  try {
    const file = await open(configPath, constants.O_RDONLY | constants.O_NONBLOCK);
    try {
      const stat = await file.stat();
      if (!stat.isFile() || stat.size > 256) return "";
      const buffer = Buffer.alloc(257);
      const { bytesRead } = await file.read(buffer, 0, buffer.length, 0);
      if (bytesRead > 256) return "";
      const id = buffer.toString("utf8", 0, bytesRead).trim();
      return isWorkspaceID(id) ? id : "";
    } finally {
      await file.close();
    }
  } catch {
    return "";
  }
}

export default Plugin.define({
  id: "opendesign-usage",
  setup(context) {
    const [state, setState] = createSignal<State>({ workspaceID: "", status: "loading", last: null });
    const [now, setNow] = createSignal(Date.now());
    let disposed = false;
    let timer: ReturnType<typeof setTimeout> | undefined;
    let active: AbortController | undefined;
    let refreshAt = 0;

    const selectWorkspace = (id: string) => {
      if (id === state().workspaceID && state().status !== "loading") return;
      if (id === state().workspaceID && id) return;
      if (id !== state().workspaceID) active?.abort();
      refreshAt = 0;
      setState({ workspaceID: id, status: id ? "loading" : "setup", last: null });
    };

    async function refresh(id: string, controller: AbortController) {
      try {
        const quota = await readQuota(velaPath, id, controller.signal);
        if (disposed || controller.signal.aborted) return;
        // The file can change between scheduled checks while Vela is running.
        const selected = await workspace();
        if (disposed || controller.signal.aborted) return;
        if (selected !== id) {
          selectWorkspace(selected);
          return;
        }
        const time = Date.now();
        refreshAt = time + refreshInterval;
        setNow(time);
        const previous = state().last;
        const last = quota ? { workspaceID: id, quota, cached: false }
          : previous?.workspaceID === id ? { ...previous, cached: true } : null;
        setState({ workspaceID: id, status: quota ? "ready" : "unavailable", last });
      } finally {
        active = undefined;
      }
    }

    async function tick() {
      const id = await workspace();
      if (disposed) return;
      const time = Date.now();
      setNow(time);
      selectWorkspace(id);
      if (id && !active && time >= refreshAt) {
        active = new AbortController();
        void refresh(id, active);
      }
      timer = setTimeout(() => void tick(), selectionInterval);
    }

    const removeSlot = context.ui.slot({
      append: "sidebar.content",
      render: () => {
        const text = () => context.theme.text;
        const row = () => {
          const current = state();
          const quota = visibleQuota(current.last, current.workspaceID, now());
          return quota ? formatQuota(quota, now()) : null;
        };
        const status = () => {
          switch (state().status) {
            case "setup": return "Set workspace to track quota";
            case "loading": return "loading...";
            default: return "Quota unavailable";
          }
        };
        return (
          <box flexDirection="column">
            <text fg={text().base}>
              <b>OpenDesign</b>
              <span style={{ fg: text().muted }}> [Go Plus]</span>
              <Show when={row() && state().last?.cached}>
                <span style={{ fg: text().feedback.warning.base }}> cached</span>
              </Show>
            </text>
            <Show when={row()} fallback={<text fg={text().muted}>{"  "}{status()}</text>}>
              {(meter) => (
                <box flexDirection="column">
                  <text>
                    {"  "}<b>7d</b><span style={{ fg: text().muted }}>{meter().reset}</span>
                  </text>
                  <text fg={text().feedback[meter().tone].base}>
                    {"  "}{meter().bar} {meter().label}
                  </text>
                </box>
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
