import { Plugin } from "@opencode/plugin/tui";
import { Memory } from "./rpc.ts";

export default Plugin.define({
  id: Memory.id,
  async setup(ctx) {
    const { dialog } = ctx.ui;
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
          const { versions, revision, personal, state } = notes[Number(pick)];
          const { key, kind, text, anchor } = versions[0];
          const edit = { personal, key, expected: revision };
          const action = await dialog.select({
            title: `${key} · ${kind} · ${state === "derived" ? `inferred from ${versions[0].projects} projects` : state}`,
            options: [
              { title: "Read", value: "read" },
              ...(!anchor ? [{ title: state === "derived" ? "Edit as Personal" : "Edit", value: "edit" }] : []),
              { title: "Forget", value: "forget" },
            ],
          });
          if (action === "read") await dialog.alert({
            title: key, message: versions.map((v: any) => `${v.host ?? "inferred"}: ${v.text}`).join("\n\n"),
          });
          if (action === "edit") {
            const updated = await dialog.prompt({ title: key, value: text });
            if (updated?.trim() && updated !== text) await call({ ...edit, action: "correct", text: updated });
          }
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
