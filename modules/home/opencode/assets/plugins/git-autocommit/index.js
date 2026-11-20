// Автокоммит правок агента: один коммит в конце хода.
//
// Границы хода — события session.execution.* (v2). На started снимаем
// отпечатки всех грязных файлов, на succeeded/failed/interrupted через
// IDLE_DELAY сравниваем и коммитим только изменившиеся пути. Так ловятся
// и правки через shell (форматтеры, sed), а не только edit/write.
//
// Сообщение пишет модель текущей сессии (ctx.generate.text) по диффу;
// если модель не ответила — шаблон. В репозитории с
// `git config opencode.autocommit false` плагин молчит.
//
// Сабагенты пропускаются: их правки попадут в коммит родителя.

import { Plugin } from "@opencode/plugin"
import { capture, changed, commit, guard, isEnabled, promptFor, repoRoot } from "./commit.js"

const IDLE_DELAY = 1500
const MESSAGE_TIMEOUT = 30_000

function subject(text) {
  const line =
    String(text ?? "")
      .split("\n")
      .map((value) => value.trim())
      .find(Boolean) ?? ""
  return line
    .replace(/^[`"'*]+/, "")
    .replace(/[`"'*]+$/, "")
    .replace(/\s+/g, " ")
    .slice(0, 72)
}

function fallback(count) {
  return `chore: opencode (${count} файлов)`
}

function withTimeout(promise, ms) {
  let timer
  return Promise.race([
    promise,
    new Promise((_, reject) => {
      timer = setTimeout(() => reject(new Error("таймаут")), ms)
    }),
  ]).finally(() => clearTimeout(timer))
}

// Событие может быть завёрнуто в payload/syncEvent и иметь суффикс .1.
function unwrap(raw) {
  const envelope = raw?.payload ?? raw
  return envelope?.type === "sync" && envelope.syncEvent ? envelope.syncEvent : envelope
}

export default Plugin.define({
  id: "local.git-autocommit",
  async setup(ctx) {
    const sessions = new Map()
    const pending = new Map()
    const controller = new AbortController()
    let queue = Promise.resolve()
    let stopped = false

    const sessionInfo = async (sessionID) => {
      try {
        return await ctx.session.get({ sessionID })
      } catch {
        return null
      }
    }

    const message = async (sessionID, root, entries, kind) => {
      let text = ""
      try {
        const session = await sessionInfo(sessionID)
        const model = session?.model
        const out = await withTimeout(
          ctx.generate.text({ prompt: promptFor(root, entries), ...(model ? { model } : {}) }),
          MESSAGE_TIMEOUT,
        )
        text = out?.text ?? ""
      } catch (error) {
        console.error("[git-autocommit] сообщение не сгенерировано:", String(error?.message ?? error))
      }
      const line = subject(text) || fallback(entries.length)
      return kind === "succeeded" || /^wip:/i.test(line) ? line : `wip: ${line}`
    }

    const flush = async (sessionID, root, entries, kind) => {
      if (stopped) return
      const blocked = guard(root)
      if (blocked) {
        console.error(`[git-autocommit] пропуск (${blocked})`)
        return
      }
      const text = await message(sessionID, root, entries, kind)
      try {
        commit(root, entries, text)
        console.error(`[git-autocommit] ${text}`)
      } catch (error) {
        console.error("[git-autocommit] коммит не прошёл:", String(error?.stderr ?? error?.message ?? error))
      }
    }

    const start = async (sessionID) => {
      const session = await sessionInfo(sessionID)
      if (!session || session.parentID) {
        sessions.delete(sessionID)
        return
      }
      const dir = session.location?.directory ?? ctx.location.directory
      const root = repoRoot(dir)
      if (!root || !isEnabled(root)) {
        sessions.delete(sessionID)
        return
      }
      // Повторный started в том же ходу не должен сбрасывать базу:
      // иначе правки до него выпадут из коммита.
      if (sessions.get(sessionID)?.base) return
      sessions.set(sessionID, { root, base: capture(root) })
    }

    const idle = (sessionID, kind) => {
      const current = sessions.get(sessionID)
      if (!current?.base) return
      const turn = { root: current.root, base: current.base, kind }
      sessions.set(sessionID, { root: current.root, base: null })
      pending.set(sessionID, turn)

      setTimeout(() => {
        if (!pending.delete(sessionID)) return
        const entries = changed(turn.base, capture(turn.root))
        if (entries.length === 0) return
        queue = queue
          .then(() => flush(sessionID, turn.root, entries, kind))
          .catch((error) => console.error("[git-autocommit] ошибка:", String(error)))
      }, IDLE_DELAY)
    }

    void (async () => {
      for await (const raw of ctx.event.subscribe({ signal: controller.signal })) {
        const event = unwrap(raw)
        const type = String(event?.type ?? "").replace(/\.1$/, "")
        const sessionID = event?.data?.sessionID
        if (!sessionID) continue
        if (type === "session.execution.started") await start(sessionID)
        else if (type === "session.execution.succeeded") idle(sessionID, "succeeded")
        else if (type === "session.execution.failed") idle(sessionID, "failed")
        else if (type === "session.execution.interrupted") idle(sessionID, "interrupted")
      }
    })().catch((error) => {
      if (!controller.signal.aborted) console.error("[git-autocommit] поток событий:", String(error))
    })

    return () => {
      stopped = true
      controller.abort()
      // Короткоживущий сервер (opencode run) умирает раньше таймера:
      // успеваем сохранить ход хотя бы с шаблонным сообщением.
      for (const turn of pending.values()) {
        try {
          const entries = changed(turn.base, capture(turn.root))
          if (entries.length === 0) continue
          const text = fallback(entries.length)
          commit(turn.root, entries, turn.kind === "succeeded" ? text : `wip: ${text}`)
          console.error(`[git-autocommit] ${text}`)
        } catch (error) {
          console.error("[git-autocommit] сброс при выключении:", String(error?.stderr ?? error?.message ?? error))
        }
      }
      pending.clear()
    }
  },
})
