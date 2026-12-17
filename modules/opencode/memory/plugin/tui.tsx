/** @jsxImportSource @opentui/solid */
import { Plugin } from "@opencode/plugin/tui";
import { createEffect, createSignal, For, onCleanup, Show } from "solid-js";
import { Memory } from "./rpc.ts";

type Row = { key: string; personal: boolean; state: string; kind: string; text: string };
type Action = { title: string; description?: string; run: () => unknown };
const date = (at: number) => (at ? new Date(at * 1000).toLocaleString() : "Not yet");
const time = (at: number) => (at ? new Date(at * 1000).toTimeString().slice(0, 5) : "—");
const group = "Memory";

export default Plugin.define({
  id: Memory.id,
  async setup(ctx) {
    const { dialog, router } = ctx.ui;
    const [settings, save] = ctx.storage.store<Record<string, boolean>>("memory-panel", { initial: {} });
    const toggle = () =>
      void save((draft) => {
        draft.open = !draft.open;
      });
    const session = () => {
      const route = router.current();
      return route.type === "session" ? route.sessionID : undefined;
    };
    const [state, setState] = createSignal<any>();
    const toast = (message: string) => ctx.ui.toast.show({ message });
    async function call(action: string, options: Record<string, unknown> = {}, id = session()) {
      const data: any = await ctx.client
        .rpc(Memory)
        .manage({ action, session: id, ...options }, { location: ctx.location });
      if (data.paused && !["dashboard", "pause"].includes(action)) throw new Error("Resume memory first");
      return data;
    }
    let sequence = 0;
    async function refresh(id = session()) {
      const token = ++sequence;
      const data = await call("dashboard", {}, id).catch(() => null);
      if (token === sequence) setState(data);
    }
    async function run(task: () => unknown) {
      try {
        await task();
      } catch (error) {
        toast((error as any)?.message ?? "Memory unavailable");
      } finally {
        void refresh();
      }
    }
    async function choose(title: string, actions: Action[]) {
      const i = await dialog.select({
        title,
        options: actions.map(({ title, description }, value) => ({
          title,
          description,
          value: String(value),
        })),
      });
      if (i !== undefined) await actions[Number(i)].run();
    }
    async function pause() {
      if (!session()) return toast("Open a session first");
      const info = await call("dashboard");
      await call(info.paused ? "resume" : "pause");
      toast(info.paused ? "Memory resumed" : "Memory paused for this session");
    }
    async function dream() {
      const d = await call("dream");
      await dialog.alert({
        title: "Dream · local consolidation",
        message: `${d.promoted} promoted · ${d.discarded} discarded · ${d.expired} expired\n${d.suggestions} related candidates · ${d.conflicts} unresolved conflicts`,
      });
    }
    async function add() {
      const area = await dialog.select({
        title: "Save to",
        options: [
          { title: "Current project", value: "project" },
          { title: "Personal · all projects", value: "personal" },
        ],
      });
      if (!area) return;
      const kind = await dialog.select({
        title: "Memory type",
        options: ["decision", "preference", "handoff", "fact"].map((value) => ({ title: value, value })),
      });
      if (!kind) return;
      const key = (await dialog.prompt({ title: "Topic key", placeholder: "build-check" }))?.trim();
      if (!key) return;
      const text = await dialog.prompt({
        title: `${key} · statement`,
        placeholder: "One short, non-sensitive statement",
      });
      if (!text?.trim()) return;
      await call("save", { personal: area === "personal", key, kind, text });
      toast("Saved locally");
    }
    async function detail(row: Row) {
      const { key, personal } = row;
      const data = await call("detail", { key, personal });
      const versions = data.versions;
      const candidates = data.candidates;
      const conflict = ["conflict", "disputed"].includes(data.state);
      const base = { key, personal, expected: data.revision, ticket: data.ticket };
      const actions: Action[] = [];
      async function edit(text: string, chosen?: any) {
        if (!text.trim()) return;
        let anchor;
        if (versions.some((v: any) => v.anchor)) {
          anchor = await dialog.prompt({
            title: "Rechecked file:start-end",
            placeholder: chosen?.anchor?.location ?? "schema.sql:8-10",
          });
          if (!anchor) return;
        }
        if (
          await dialog.confirm({
            title: conflict ? "Resolve all competing versions?" : "Replace note?",
            message: text,
          })
        ) {
          await call("correct", {
            ...base,
            text,
            anchor,
            chosen: chosen?.source,
            target_host: chosen?.target_host,
          });
          toast("Updated locally");
        }
      }
      for (const [index, v] of [...versions, ...candidates].entries()) {
        const candidate = index >= versions.length;
        const label = candidate ? (v.quote ? "Agent proposal" : "Candidate") : v.host;
        const origin = candidate
          ? "Awaiting review"
          : v.agent_reviewed
            ? "Reviewed agent proposal"
            : v.evidence?.length
              ? `${v.evidence.length} user statement(s)`
              : "Explicit change";
        const info = [
          v.text,
          v.quote && `User: ${v.quote}`,
          v.check_id && `Tool reference (not proof of success): ${v.check_id}`,
          `${label} · ${date(v.time ?? v.created)}`,
          `${personal ? "Personal" : "Project"} · ${v.kind} · ${origin}`,
          v.target_host && `Target: ${v.target_host}`,
          data.reason && `Last recall: ${data.reason}`,
          v.anchor && `${v.anchor.location ?? "File"} · ${v.anchor.status}`,
          v.review_required && "Source needs review",
          v.message && `Message: ${v.message}`,
          v.expires && `Expires: ${date(v.expires)}`,
          v.requires?.length && `Requires: ${v.requires.map((r: string) => r.slice(0, 10)).join(", ")}`,
          data.similar && `Similar (${data.similar.score}%, review only): ${data.similar.text}`,
        ]
          .filter(Boolean)
          .join("\n");
        actions.push({
          title: `${label} · ${v.text}`,
          description: "Details",
          run: () => dialog.alert({ title: key, message: info }),
        });
        if (v.session)
          actions.push({
            title: `Open source · ${label}`,
            description: v.message,
            run: async () => {
              await ctx.data.session.sync(v.session);
              if (!ctx.data.session.get(v.session)) return toast("Source session unavailable");
              router.navigate({ type: "session", sessionID: v.session });
            },
          });
        if (conflict)
          actions.push({
            title: `Keep ${label} · ${v.text}`,
            description: "Resolve",
            run: () => edit(v.text, v),
          });
        if (data.state === "candidate" && !candidates.slice(0, index).some((p: any) => p.text === v.text))
          actions.push({
            title: `Approve ${v.kind} · ${v.text}`,
            run: async () => {
              if (await dialog.confirm({ title: "Approve this version and close review?", message: info })) {
                await call("approve", { ...base, text: v.text });
                toast("Approved locally");
              }
            },
          });
      }
      if (data.state === "candidate") {
        actions.push({
          title: "Dismiss candidate",
          run: async () => {
            if (await dialog.confirm({ title: "Discard candidate?", message: key }))
              await call("dismiss", base);
          },
        });
      } else {
        if (versions.length)
          actions.push({
            title: conflict ? "Write a resolution" : "Edit note",
            run: async () => {
              const text = await dialog.prompt({ title: `Replace · ${key}`, value: versions[0].text });
              if (text) await edit(text);
            },
          });
        actions.push({
          title: "Version history",
          description: `${data.history.length} events`,
          run: () =>
            dialog.alert({
              title: `History · ${key}`,
              message: data.history
                .slice(-20)
                .reverse()
                .map(
                  (e: any) =>
                    `${date(e.time)} · ${e.host} · ${e.action} ${e.id.slice(0, 8)}${e.parents.length ? " ← " + e.parents.map((id: string) => id.slice(0, 8)).join(", ") : ""}`,
                )
                .join("\n"),
            }),
        });
        actions.push({
          title: "Forget",
          description: `${data.linked} linked topics`,
          run: async () => {
            if (
              await dialog.confirm({
                title: "Forget and withdraw linked notes?",
                message: `${key} · ${data.linked} linked topics. This also applies to paired copies.`,
              })
            ) {
              await call("forget", base);
              toast("Forgotten locally");
            }
          },
        });
      }
      await choose(`${data.reason ?? data.state} · ${key}`, actions);
    }
    async function browse(view = "all") {
      let offset = 0,
        query = "";
      for (;;) {
        const data = await call("browse", { view, offset, query });
        const rows: Row[] = data.rows;
        const options = rows.map((r, i) => ({
          title: r.text || r.key,
          value: String(i),
          category: r.personal ? "Personal" : "Project",
          description: r.state === "active" ? r.kind : r.state,
          footer: /^(auto|fix)-/.test(r.key) ? "" : r.key,
        }));
        const controls = [
          "Search all pages",
          "Filter",
          "Save note",
          ...(offset ? ["Previous page"] : []),
          ...(data.more ? ["Next page"] : []),
        ];
        const pick = await dialog.select({
          title: `Memory · ${view}${query ? " · " + query : ""}${!rows.length ? " · empty" : ""}`,
          options: [...options, ...controls.map((title) => ({ title, value: title, category: "Manage" }))],
        });
        if (pick === undefined) return;
        if (pick === "Next page") {
          offset += 40;
          continue;
        }
        if (pick === "Previous page") {
          offset -= 40;
          continue;
        }
        if (pick === "Save note") {
          await add();
          continue;
        }
        if (pick === "Filter") {
          const filter = await dialog.select({
            title: "Memory filter",
            options: ["all", "personal", "project", "recalled", "pending", "conflicts"].map((value) => ({
              title: value,
              value,
            })),
          });
          if (filter) {
            view = filter;
            offset = 0;
            query = "";
          }
          continue;
        }
        if (pick === "Search all pages") {
          const q = await dialog.prompt({ title: "Find by text or key", placeholder: "Empty to clear" });
          if (q !== undefined) {
            query = q;
            offset = 0;
          }
          continue;
        }
        await detail(rows[Number(pick)]);
        return;
      }
    }
    const text = () => ctx.theme.text;
    function Panel(props: { id: string }) {
      createEffect(() => {
        const id = props.id;
        setState(undefined);
        void refresh(id);
        const timer = setInterval(() => void refresh(id), 10000);
        onCleanup(() => {
          sequence++;
          clearInterval(timer);
        });
      });
      const label = () =>
        state() === undefined
          ? "Connecting"
          : !state()
            ? "Offline"
            : state().paused
              ? "Paused"
              : state().embedding === "ready"
                ? "Ready"
                : state().embedding;
      return (
        <box flexDirection="column">
          <box
            onMouseUp={(e) => {
              if (e.button === 0) toggle();
            }}
          >
            <text fg={text().base}>
              {settings.open ? "▼ " : "▶ "}
              <b>Memory</b>
              <span style={{ fg: text().muted }}> · {label()}</span>
            </text>
          </box>
          <Show when={state()}>
            {(s) => (
              <>
                <box
                  onMouseUp={(e) => {
                    if (e.button === 0) void run(() => browse(s().turn?.notes.length ? "recalled" : "all"));
                  }}
                >
                  <text fg={text().muted}>
                    {"  "}
                    {s().project + s().personal} notes · {s().turn?.notes.length ?? 0} recalled
                  </text>
                </box>
                <box
                  onMouseUp={(e) => {
                    if (e.button === 0) void run(() => browse(s().conflicts ? "conflicts" : "all"));
                  }}
                >
                  <text fg={s().conflicts ? text().feedback.warning.base : text().muted}>
                    {"  "}
                    {s().conflicts
                      ? `${s().conflicts} conflicts · Review`
                      : !s().paired
                        ? "Local only"
                        : s().unconfirmed
                          ? `${s().unconfirmed} awaiting receipt`
                          : `Paired · ack ${time(s().receipt)}`}
                  </text>
                </box>
                <Show when={settings.open}>
                  <text fg={text().muted}>
                    {"  "}
                    {s().local ? "Local" : "Project"} {s().project} · Personal {s().personal}
                  </text>
                  <text fg={text().muted}>
                    {"  "}Last turn · {s().turn?.bytes ?? 0} B
                  </text>
                  <Show when={s().turn?.activity}>
                    <text fg={text().base}>
                      {"  "}
                      {s().turn?.activity}
                    </text>
                  </Show>
                  <box
                    onMouseUp={(e) => {
                      if (e.button === 0) void run(() => browse("pending"));
                    }}
                  >
                    <text fg={text().muted}>
                      {"  "}
                      {s().candidates} candidates · Review
                    </text>
                  </box>
                  <text fg={text().muted}>
                    {"  "}Dream {time(s().lastDream)} · +{s().dream?.promoted ?? 0}
                  </text>
                  <box flexDirection="row" marginLeft={2} gap={2}>
                    <For each={["Browse", s().paused ? "Resume" : "Pause", "Dream"]}>
                      {(name) => (
                        <box
                          onMouseUp={(e) => {
                            if (e.button === 0)
                              void run(name === "Browse" ? () => browse() : name === "Dream" ? dream : pause);
                          }}
                        >
                          <text fg={ctx.theme.hue.accent[400]}>{name}</text>
                        </box>
                      )}
                    </For>
                  </box>
                </Show>
              </>
            )}
          </Show>
        </box>
      );
    }
    const unregister = ctx.ui.slot({ append: "sidebar.content", render: (p) => <Panel id={p.sessionID} /> });
    const commands: [string, string, () => unknown][] = [
      ["browse", "Browse memories", () => browse()],
      ["save", "Save a note", add],
      ["recall", "Explain last recall", () => browse("recalled")],
      ["conflicts", "Resolve conflicts", () => browse("conflicts")],
      ["pending", "Review candidates", () => browse("pending")],
      ["pause", "Pause or resume session", pause],
      ["dream", "Run Dream", dream],
      ["toggle", "Expand or collapse memory", toggle],
    ];
    ctx.keymap.layer(() => ({
      mode: "global",
      commands: commands.map(([name, title, task]) => ({
        id: `memory.${name}`,
        title,
        group,
        palette: true,
        slash: { name: `memory-${name}` },
        run: () => run(task),
      })),
    }));
    return () => {
      sequence++;
      unregister();
    };
  },
});
