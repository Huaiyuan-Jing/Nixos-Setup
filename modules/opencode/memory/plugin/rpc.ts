import { Rpc } from "@opencode/plugin/rpc";

export const Memory = Rpc.define({
  id: "opencode-memory",
  methods: {
    manage: {
      input: {
        type: "object", required: ["action"], additionalProperties: false,
        properties: {
          action: { type: "string", enum: ["manage", "enable", "disable", "correct", "forget", "promote"] },
          personal: { type: "boolean" }, key: { type: "string" },
          text: { type: "string" }, expected: { type: "string" },
        },
      },
      output: { type: "object", additionalProperties: true },
    },
  },
  events: {},
});
