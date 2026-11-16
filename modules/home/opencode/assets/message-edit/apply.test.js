// Самопроверка чистой подмены: node apply.test.js

import assert from "node:assert/strict"
import { applyEdits } from "./apply.js"

const text = (value) => ({ type: "text", text: value })
const tool = { type: "tool-call", id: "call_1", name: "read", input: {} }
const assistant = (id, content) => ({ id, role: "assistant", content })

const messages = [
  assistant("msg_1", [{ type: "reasoning", text: "старая мысль" }, text("Сейчас проверю"), tool, text("банан")]),
  assistant("msg_2", [text("груша")]),
  assistant("msg_3", [text("слива")]),
  { id: "msg_4", role: "user", content: [text("привет")] },
]

const edits = new Map([
  ["msg_1", { text: "яблоко", reasoning: "я хотел фрукт" }],
  ["msg_2", { reasoning: "передумал" }],
  ["msg_3", { text: "" }],
])

applyEdits(messages, edits)

const texts = (message) => message.content.filter((part) => part.type === "text").map((part) => part.text)
assert.deepEqual(texts(messages[0]), ["я хотел фрукт\n\n", "яблоко"])
assert.equal(messages[0].content.filter((part) => part.type === "tool-call").length, 1)
assert.equal(messages[0].content.filter((part) => part.type === "reasoning").length, 0)
assert.deepEqual(texts(messages[1]), ["передумал\n\n", "груша"])
assert.deepEqual(texts(messages[2]), [""])
assert.deepEqual(texts(messages[3]), ["привет"])

// Повторный вызов не должен плодить вставленный текст.
applyEdits(messages, edits)
assert.deepEqual(texts(messages[0]), ["я хотел фрукт\n\n", "яблоко"])
assert.deepEqual(texts(messages[1]), ["передумал\n\n", "груша"])

console.log("apply.test.js: ok")
