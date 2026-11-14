// Серверная часть нужна только чтобы opencode считал пакет валидным:
// без неё в футере появляется «plugin failed». Вся работа — в tui.tsx.

import { Plugin } from "@opencode/plugin"

export default Plugin.define({
  id: "local.deepseek-peak",
  setup() {},
})
