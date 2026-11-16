import { Rpc } from "@opencode/plugin/rpc"

const field = { type: "string", enum: ["text", "reasoning"] }

export const MessageEdit = Rpc.define({
  id: "local.message-edit",
  methods: {
    save: {
      input: {
        type: "object",
        properties: {
          sessionID: { type: "string" },
          messageID: { type: "string" },
          field,
          value: { type: "string" },
        },
        required: ["sessionID", "messageID", "field", "value"],
        additionalProperties: false,
      },
      output: { type: "object", properties: {}, additionalProperties: false },
    },
    clear: {
      input: {
        type: "object",
        properties: {
          sessionID: { type: "string" },
          messageID: { type: "string" },
          field,
        },
        required: ["sessionID", "messageID"],
        additionalProperties: false,
      },
      output: { type: "object", properties: {}, additionalProperties: false },
    },
  },
  events: {},
})
