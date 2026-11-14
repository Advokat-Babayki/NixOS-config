// Кнопка озвучки: тот же скрипт, что и из терминала, но с текущим sessionID.
// Путь подставляется на сборке (writeText в modules/home/opencode/default.nix).

import { Plugin } from "@opencode/plugin/tui"

const SPEAK = "@speak@"

export default Plugin.define({
  id: "local.tts",
  setup(ctx) {
    const speak = () => {
      const route = ctx.ui.router.current()
      if (route.type !== "session") {
        ctx.ui.toast.show({ message: "Открой сессию", variant: "warning" })
        return
      }
      ctx.ui.toast.show({ message: "Озвучиваю последний ответ", duration: 1500 })
      Bun.spawn([SPEAK, route.sessionID], {
        stdio: ["ignore", "ignore", "ignore"],
      }).unref()
    }

    ctx.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "tts.speak",
          title: "Озвучить последний ответ",
          group: "TTS",
          bind: "alt+s",
          palette: true,
          slash: { name: "speak" },
          run: speak,
        },
      ],
    }))

    ctx.ui.slot({
      append: "prompt.footer.status",
      render: () => (
        <box onMouseUp={speak}>
          <text fg={ctx.theme.text.muted}>🔊</text>
        </box>
      ),
    })
  },
})
