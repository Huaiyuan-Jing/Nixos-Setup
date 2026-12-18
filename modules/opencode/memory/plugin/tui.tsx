import { Plugin } from "@opencode/plugin/tui";
import type { TextareaRenderable } from "@opentui/core";
import { Memory } from "./rpc.ts";

export default Plugin.define({
  id: Memory.id,
  async setup(ctx) {
    const { dialog } = ctx.ui;
    function editText(key: string, text: string) {
      return new Promise<string | undefined>((resolve) => {
        let input: TextareaRenderable;
        function save() {
          // The engine stores one statement, even when pasting multiple lines.
          const value = input.plainText.replace(/[\r\n\t]+/g, " ").trim();
          if (!value || Array.from(value).length > 400) {
            ctx.ui.toast.show({ message: "Enter 1–400 characters" });
            return;
          }
          resolve(value);
          dialog.clear();
        }
        dialog.show(() => (
          <box paddingX={2} gap={1}>
            <text fg={ctx.theme.text.base}>{key}</text>
            <textarea ref={(node) => { input = node; }} focused initialValue={text}
              height={Math.max(3, Math.min(10, ctx.renderer.height - 10))} wrapMode="word"
              focusedTextColor={ctx.theme.text.base} focusedBackgroundColor="transparent"
              keyBindings={[{ name: "return", action: "submit" }]} onSubmit={save} />
            <box flexDirection="row" justifyContent="space-between">
              <text fg={ctx.theme.text.base}>Esc cancel · 400 characters max</text>
              <text fg={ctx.theme.text.base} onMouseDown={save}>Enter save</text>
            </box>
          </box>
        ), () => resolve(undefined));
        dialog.set({ size: "large", centered: true });
      });
    }
    const call = (input: any): Promise<any> => ctx.client.rpc(Memory).manage(input, { location: ctx.location });
    async function open() {
      let query = "";
      while (true) {
        const { enabled, notes } = await call({ action: "manage" });
        const personal = notes.filter((n: any) => n.personal).length;
        const rows = notes.map((n: any, i: number) => ({
          title: n.versions[0].key, value: String(i), category: n.state === "derived" ? "Personal · inferred" : n.personal ? "Personal" : "Project",
          description: n.versions.map((v: any) => v.text).join(" · "),
        })).filter((r: any) => `${r.title} ${r.description}`.toLowerCase().includes(query.toLowerCase()));
        const pick = await dialog.select({
          title: `Memory · Project ${notes.length - personal} · Personal ${personal}`,
          options: [
            { title: `Auto memory · ${enabled ? "On" : "Off"} for this project`, value: "toggle" },
            { title: query ? `Search: ${query} · clear` : "Search memories", value: "search" },
            ...rows,
          ],
        });
        if (pick === undefined) return;
        if (pick === "toggle") await call({ action: enabled ? "disable" : "enable" });
        else if (pick === "search") query = query ? "" : (await dialog.prompt({ title: "Search key or text" })) ?? "";
        else {
          const { versions, revision, personal, state, promotable } = notes[Number(pick)];
          const { key, kind, text, anchor } = versions[0];
          const edit = { personal, key, expected: revision };
          const action = await dialog.select({
            title: `${key} · ${kind} · ${state === "derived" ? `inferred from ${versions[0].projects} projects` : state}`,
            options: [
              { title: "Read", value: "read" },
              ...(!anchor ? [{ title: state === "derived" ? "Edit as Personal" : "Edit", value: "edit" }] : []),
              ...(promotable ? [{ title: "Promote to Personal", value: "promote" }] : []),
              { title: "Forget", value: "forget" },
            ],
          });
          if (action === "read") await dialog.alert({
            title: key, message: versions.map((v: any) => `${v.host ?? "inferred"}: ${v.text}`).join("\n\n"),
          });
          if (action === "edit") {
            const updated = await editText(key, text);
            if (updated?.trim() && updated !== text) await call({ ...edit, action: "correct", text: updated });
          }
          if (action === "promote" && await dialog.confirm({ title: `Move ${key} to all projects?`, message: text }))
            await call({ ...edit, action });
          if (action === "forget" && await dialog.confirm({ title: `Forget ${key}?`, message: text }))
            await call({ ...edit, action });
        }
      }
    }
    ctx.keymap.layer(() => ({
      mode: "global",
      commands: [{
        id: "memory.open", title: "Memory", palette: true, slash: { name: "memory" },
        run: () => open().catch((e) => ctx.ui.toast.show({ message: e.message })),
      }],
    }));
  },
});
