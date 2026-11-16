// TUI-часть: выбрать прошлый ответ, открыть его в $EDITOR и отправить
// правку серверному плагину. В чате и в БД ничего не меняется — подмена
// живёт только в исходящем запросе.
//
// openEditor повторяет встроенный /editor: renderer.suspend() отдаёт
// терминал внешнему редактору, после выхода — resume(). Альтернатива,
// dialog.prompt, рисует textarea высотой в одну строку и для ответов
// на несколько экранов не годится.

import { spawn } from "node:child_process"
import { readFile, rm, writeFile } from "node:fs/promises"
import os from "node:os"
import path from "node:path"
import { Plugin } from "@opencode/plugin/tui"
import { MessageEdit } from "./rpc.js"

type Renderer = {
  suspend(): void
  resume(): void
  requestRender(): void
  currentRenderBuffer: { clear(): void }
}

type Part = { type: string; text?: string }
type Assistant = {
  id: string
  type: "assistant"
  content: Part[]
  time: { created: number; completed?: number }
}

async function openEditor(input: { value: string; renderer: Renderer; cwd?: string }) {
  const editor = process.env.VISUAL || process.env.EDITOR
  if (!editor) throw new Error("Не задан $VISUAL или $EDITOR")

  const file = path.join(os.tmpdir(), `opencode-message-edit-${Date.now()}.md`)
  await writeFile(file, input.value)
  input.renderer.suspend()
  input.renderer.currentRenderBuffer.clear()

  try {
    await new Promise<void>((resolve, reject) => {
      const [command, ...args] = editor.split(" ")
      const child = spawn(command!, [...args, file], {
        cwd: input.cwd,
        stdio: ["inherit", "inherit", "inherit"],
      })
      child.on("error", reject)
      child.on("exit", (code, signal) => {
        if (code === 0) return resolve()
        reject(new Error(`Редактор завершился с ${signal ? `сигналом ${signal}` : `кодом ${code}`}`))
      })
    })
    return await readFile(file, "utf8")
  } finally {
    await rm(file, { force: true }).catch(() => {})
    input.renderer.currentRenderBuffer.clear()
    input.renderer.resume()
    input.renderer.requestRender()
  }
}

const join = (message: Assistant, field: "text" | "reasoning") =>
  message.content
    .filter((part) => part.type === field)
    .map((part) => part.text ?? "")
    .join("")

const preview = (value: string) => {
  const line = value.trim().split("\n").find((item) => item.trim()) ?? "(пусто)"
  return line.length > 72 ? `${line.slice(0, 71)}…` : line
}

const errorText = (error: unknown) => {
  if (error instanceof Error) return error.message
  if (error && typeof error === "object" && "message" in error && typeof error.message === "string") {
    const type = "type" in error && typeof error.type === "string" ? `${error.type}: ` : ""
    return `${type}${error.message}`
  }
  try {
    return JSON.stringify(error)
  } catch {
    return String(error)
  }
}

export default Plugin.define({
  id: "local.message-edit",
  setup(ctx) {
    const open = async (field: "text" | "reasoning") => {
      const route = ctx.ui.router.current()
      if (route.type !== "session") {
        ctx.ui.toast.show({ message: "Открой сессию", variant: "warning" })
        return
      }

      const sessionID = route.sessionID
      const session = ctx.data.session.get(sessionID)
      if (!session) return

      const messages = (ctx.data.session.message.list(sessionID) as Assistant[])
        .filter((message) => message.type === "assistant" && message.time.completed !== undefined)
        .filter((message) => message.content.some((part) => part.type === field && part.text))
        .reverse()
      if (messages.length === 0) {
        ctx.ui.toast.show({
          message: field === "text" ? "В сессии нет ответов" : "В сессии нет размышлений",
          variant: "warning",
        })
        return
      }

      const location = { directory: session.location.directory }
      const messageID = await ctx.ui.dialog.select({
        title: field === "text" ? "Переписать ответ" : "Переписать размышление",
        placeholder: "Найти сообщение…",
        current: messages[0]!.id,
        options: messages.map((message) => ({
          title: preview(join(message, field)),
          value: message.id,
          description: `${new Date(message.time.created).toLocaleString()}${field === "reasoning" ? " · reasoning" : ""}`,
          footer: "ctrl+r — сбросить правку",
        })),
        actions: [
          {
            bind: "ctrl+r",
            title: "Сбросить правку",
            side: "right",
            onTrigger: (value) => {
              void ctx.client
                .rpc(MessageEdit)
                .clear({ sessionID, messageID: value, field }, { location })
                .then(() => ctx.ui.toast.show({ message: "Правка сброшена", variant: "info" }))
                .catch((error) =>
                  ctx.ui.toast.show({ title: "Не удалось сбросить", message: errorText(error), variant: "error" }),
                )
            },
          },
        ],
      })
      if (!messageID) return

      const message = messages.find((item) => item.id === messageID)
      if (!message) return
      const original = join(message, field)
      if (!original) return

      const value = await openEditor({
        renderer: ctx.renderer,
        value: original,
        cwd: session.location.directory,
      }).catch((error) => {
        ctx.ui.toast.show({
          title: "Не удалось открыть редактор",
          message: errorText(error),
          variant: "error",
          duration: 5000,
        })
        return undefined
      })
      if (value === undefined || value === original) return

      try {
        await ctx.client.rpc(MessageEdit).save({ sessionID, messageID, field, value }, { location })
        ctx.ui.toast.show({
          title: "Сохранено",
          message: "Следующий запрос уйдёт с изменённой историей",
          variant: "success",
        })
      } catch (error) {
        ctx.ui.toast.show({ title: "Не удалось сохранить", message: errorText(error), variant: "error", duration: 5000 })
      }
    }

    const run = (field: "text" | "reasoning") =>
      void open(field).catch((error) =>
        ctx.ui.toast.show({ title: "Ошибка", message: errorText(error), variant: "error", duration: 5000 }),
      )

    ctx.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "local.message-edit.answer",
          title: "Переписать ответ",
          description: "Подменить прошлый ответ модели в исходящем запросе",
          group: "Правка сообщений",
          bind: "alt+r",
          palette: true,
          slash: { name: "rewrite" },
          run: () => run("text"),
        },
        {
          id: "local.message-edit.reasoning",
          title: "Переписать размышление",
          description: "Подмешать прошлое размышление как текст перед ответом",
          group: "Правка сообщений",
          bind: "alt+t",
          palette: true,
          slash: { name: "rethink" },
          run: () => run("reasoning"),
        },
      ],
    }))
  },
})
