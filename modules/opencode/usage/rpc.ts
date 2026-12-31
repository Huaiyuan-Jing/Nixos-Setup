import { Rpc } from "@opencode/plugin/rpc";

export type Reading = {
  status: "ready" | "login" | "unavailable" | "hidden";
  planOnly?: boolean;
  plan?: string | null;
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
        properties: { provider: { type: "string", enum: ["openai", "commandcode", "opencode-go"] } },
      },
      output: {
        type: "object",
        additionalProperties: false,
        required: ["status"],
        properties: {
          status: { type: "string", enum: ["ready", "login", "unavailable", "hidden"] },
          planOnly: { type: "boolean" },
          subscriptionUsed: { anyOf: [{ type: "number" }, { type: "null" }] },
          plan: { anyOf: [{ type: "string" }, { type: "null" }] },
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
