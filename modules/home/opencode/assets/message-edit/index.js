// Серверная часть: хранит правки и подменяет ими историю перед каждым
// запросом к провайдеру. Хуки context и compaction получают messages с
// id из БД, поэтому правка привязана к конкретному сообщению и переживает
// перезапуск (ctx.storage).
//
// Один scan на запрос: правок в сессии мало, а кэш пришлось бы
// инвалидировать между TUI и сервером.

import { Plugin } from "@opencode/plugin"
import { applyEdits } from "./apply.js"
import { MessageEdit } from "./rpc.js"

const PREFIX = "edit/"
const key = (sessionID, messageID) => `${PREFIX}${sessionID}/${messageID}`

export default Plugin.define({
  id: "local.message-edit",
  async setup(ctx) {
    const load = async (sessionID) => {
      const prefix = `${PREFIX}${sessionID}/`
      const edits = new Map()
      let after
      for (;;) {
        const page = await ctx.storage.scan({ prefix, after, limit: 1000 })
        for (const entry of page.entries) edits.set(entry.key.slice(prefix.length), entry.value)
        if (!page.next) return edits
        after = page.next
      }
    }

    const apply = async (event) => {
      try {
        const edits = await load(event.sessionID)
        if (edits.size > 0) applyEdits(event.messages, edits)
      } catch (error) {
        // Сбой хранилища не должен ломать сам запрос к модели.
        console.error("message-edit: не удалось применить правки:", error)
      }
    }

    await ctx.rpc.register(MessageEdit, {
      save: async (input) => {
        const id = key(input.sessionID, input.messageID)
        const current = (await ctx.storage.get(id)) ?? {}
        await ctx.storage.set(id, { ...current, [input.field]: input.value })
        return {}
      },
      clear: async (input) => {
        const id = key(input.sessionID, input.messageID)
        if (input.field === undefined) {
          await ctx.storage.remove(id)
          return {}
        }
        const current = await ctx.storage.get(id)
        if (!current) return {}
        const next = { ...current }
        delete next[input.field]
        if (Object.keys(next).length === 0) await ctx.storage.remove(id)
        else await ctx.storage.set(id, next)
        return {}
      },
    })

    await ctx.session.hook("context", apply)
    await ctx.session.hook("compaction", apply)
  },
})
