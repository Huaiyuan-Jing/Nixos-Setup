/** @jsxImportSource @opentui/solid */
import { Plugin } from "@opencode/plugin/tui";
import { createSignal, For, Show } from "solid-js";
import { claudeReader } from "./claude.mjs";
import { openDesignReader, workspace } from "./opendesign.mjs";
import { createPoller, footer, formatWindow, names, ordered, usageHint } from "./panel.mjs";
import { goUsage } from "./providers.mjs";
import { Usage, type Reading } from "./rpc.ts";

type Provider = keyof typeof names;
const clock = new Intl.DateTimeFormat("en-US", { hour: "2-digit", minute: "2-digit", hourCycle: "h23" });

export default Plugin.define({
  id: Usage.id,
  async setup(context) {
    const [readings, setReadings] = createSignal<Partial<Record<Provider, Reading>>>({});
    const [updated, setUpdated] = createSignal(0);
    const [collapsed, save] = context.storage.store<Record<string, boolean>>("collapsed", { initial: {} });
    const toggle = (id: string) => void save(draft => { draft[id] = !draft[id]; });
    const active = () => context.ui.model.current()?.providerID as Provider | undefined;
    const theme = () => context.theme;
    const text = () => theme().text;
    const location = context.location;
    const remote = (provider: Provider) => (signal: AbortSignal) =>
      context.client.rpc(Usage).read({ provider }, { location, signal }) as Promise<Reading>;

    let selected = await workspace();
    const poller = createPoller({
      openai: remote("openai"),
      "claude-agent": claudeReader(),
      opendesign: openDesignReader("@vela@"),
      "opencode-go": async (signal: AbortSignal) => {
        const { data } = await context.client.experimental.usage.limits({ location }, { signal });
        return data?.go ? goUsage(data.go) : remote("opencode-go")(signal);
      },
      commandcode: remote("commandcode"),
      deepseek: remote("deepseek"),
    }, (id: Provider, reading: Reading) => {
      setReadings(previous => ({ ...previous, [id]: reading }));
      setUpdated(Date.now());
    });

    function ProviderRows(props: { id: Provider }) {
      const id = props.id;
      const reading = () => readings()[id]!;
      const meters = () => reading().windows?.map(w => formatWindow(w, updated())) ?? [];
      return (
        <box flexDirection="column" marginTop={1}>
          <box onMouseUp={event => { if (event.button === 0) toggle(id); }}>
            <text fg={active() === id ? theme().hue.accent[context.themeMode === "light" ? 300 : 200] : text().base}>
              {collapsed[id] ? "▶ " : "▼ "}<b>{reading().planOnly ? "Codex plan" : names[id]}</b>
              <Show when={reading().plan}>
                <span style={{ fg: text().muted }}> [{reading().plan}]</span>
              </Show>
              <Show when={reading().cached}>
                <span style={{ fg: text().feedback.warning.base }}> cached</span>
              </Show>
            </text>
          </box>
          <Show when={!collapsed[id]}>
            <Show when={reading().status !== "ready"}>
              <text fg={text().muted}>
                {"  "}{usageHint(reading())}
              </text>
            </Show>
            <For each={reading().balances}>{balance => <text fg={text().base}>{"  "}{balance}</text>}</For>
            <For each={meters()}>
              {meter => (
                <box flexDirection="column">
                  <text fg={text().base}>
                    {"  "}<b>{meter.label}</b><span style={{ fg: text().muted }}>{meter.reset}</span>
                  </text>
                  <text fg={text().base}>
                    {"  "}<span style={{ fg: meter.tone === "success" ? text().muted : theme().hue.accent[400] }}>{meter.fill}</span>
                    <span style={{ fg: theme().hue.gray[600] }}>{meter.empty}</span>{"  "}
                    <span style={{ fg: meter.tone === "error" ? text().feedback.error.base :
                      meter.tone === "warning" ? theme().hue.accent[400] : text().base }}>{meter.percent}</span>
                  </text>
                </box>
              )}
            </For>
          </Show>
        </box>
      );
    }

    const sidebar = context.ui.slot({
      append: "sidebar.content",
      render: () => {
        const ids = () => ordered(readings(), active()) as Provider[];
        return (
          <Show when={ids().length}>
            <box flexDirection="column">
              <box onMouseUp={event => { if (event.button === 0) toggle("all"); }}>
                <text fg={text().base}>
                  {collapsed.all ? "▶ " : "▼ "}<b>Usage</b>
                  <span style={{ fg: text().muted }}> ({ids().length})</span>
                </text>
              </box>
              <Show when={!collapsed.all}>
                <For each={ids()}>{id => <ProviderRows id={id} />}</For>
                <box marginTop={1} onMouseUp={event => { if (event.button === 0) poller.refresh(); }}>
                  <text fg={text().muted}>↻ Updated {clock.format(updated())}</text>
                </box>
              </Show>
            </box>
          </Show>
        );
      },
    });
    const hint = context.ui.slot({
      append: "prompt.footer.status",
      render: input => {
        const summary = () => {
          const id = active();
          return input.mode === "normal" && id ? footer(readings()[id]) : "";
        };
        return <Show when={summary()}>{value => <text fg={text().muted}>{value()}</text>}</Show>;
      },
    });
    context.keymap.layer(() => ({
      mode: "global",
      commands: [
        { id: "usage.refresh", title: "Refresh usage", group: "Usage", palette: true,
          slash: { name: "usage-refresh" }, run: () => poller.refresh() },
        { id: "usage.toggle", title: "Toggle usage panel", group: "Usage", palette: true,
          slash: { name: "usage-toggle" }, run: () => toggle("all") },
        ...Object.entries(names).map(([id, name]) => ({
          id: `usage.toggle.${id}`, title: `Toggle ${name} usage`, group: "Usage", palette: true,
          enabled: () => ordered(readings(), active()).includes(id), run: () => toggle(id),
        })),
      ],
    }));

    poller.refresh();
    const refresh = setInterval(poller.refresh, 60_000);
    const selection = setInterval(async () => {
      const next = await workspace();
      if (selected === next) return;
      selected = next;
      setReadings(previous => ({ ...previous, opendesign: { status: "hidden" } }));
      poller.restart("opendesign");
    }, 1_000);
    return () => {
      clearInterval(refresh);
      clearInterval(selection);
      poller.dispose();
      sidebar();
      hint();
    };
  },
});
