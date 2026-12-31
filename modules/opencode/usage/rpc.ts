import { Rpc } from "@opencode/plugin/rpc";

export type Reading = {
  status: "ready" | "login" | "unavailable" | "hidden";
  subscriptionUsed?: number | null;
  windows?: { label: string; usedPercent: number; resetsAt: number | null }[];
};

export const Usage = Rpc.define({
  id: "opencode-usage",
  methods: {
    read: {
      input: {
        type: "object",
        required: ["provider"],
        additionalProperties: false,
        properties: { provider: { type: "string", enum: ["commandcode", "opencode-go"] } },
      },
      output: {
        type: "object",
        additionalProperties: false,
        required: ["status"],
        properties: {
          status: { type: "string", enum: ["ready", "login", "unavailable", "hidden"] },
          subscriptionUsed: { anyOf: [{ type: "number" }, { type: "null" }] },
          windows: {
            type: "array",
            items: {
              type: "object",
              additionalProperties: false,
              required: ["label", "usedPercent", "resetsAt"],
              properties: {
                label: { type: "string" },
                usedPercent: { type: "number", minimum: 0, maximum: 100 },
                resetsAt: { anyOf: [{ type: "number" }, { type: "null" }] },
              },
            },
          },
        },
      },
    },
  },
  events: {},
});
