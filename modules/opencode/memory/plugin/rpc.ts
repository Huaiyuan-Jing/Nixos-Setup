import { Rpc } from "@opencode/plugin/rpc";

export const Memory = Rpc.define({
  id: "opencode-memory",
  methods: {
    manage: {
      input: {
        type: "object",
        additionalProperties: false,
        required: ["action"],
        properties: {
          action: {
            type: "string",
            enum: [
              "dashboard",
              "browse",
              "detail",
              "save",
              "correct",
              "forget",
              "approve",
              "dismiss",
              "pause",
              "resume",
              "dream",
            ],
          },
          session: { type: "string" },
          personal: { type: "boolean" },
          key: { type: "string" },
          view: { type: "string", enum: ["all", "personal", "project", "conflicts", "pending", "recalled"] },
          query: { type: "string" },
          offset: { type: "integer", minimum: 0 },
          text: { type: "string" },
          kind: { type: "string", enum: ["decision", "preference", "handoff", "fact"] },
          expected: { type: "string" },
          ticket: { type: "string" },
          chosen: { type: "string" },
          anchor: { type: "string" },
          target_host: { type: "string" },
        },
      },
      output: { type: "object", additionalProperties: true },
    },
  },
  events: {},
});
