// Плашка «DEEPSEEK PEAK» в футере промпта с обратным отсчётом до конца
// окна пиковых цен. Видна только по будням 01:00-04:00 и 06:00-10:00 UTC,
// то есть 05:00-08:00 и 10:00-14:00 по Саратову (UTC+4).

import { createSignal } from "solid-js"
import { Plugin } from "@opencode/plugin/tui"
import { peakLeft } from "./peak.js"

export default Plugin.define({
  id: "local.deepseek-peak",
  setup(ctx) {
    // Тикаем раз в 15с: минута на экране не отстаёт больше чем на 15с,
    // а лишних перерисовок почти нет.
    const [now, setNow] = createSignal(new Date())
    const timer = setInterval(() => setNow(new Date()), 15_000)

    ctx.ui.slot({
      append: "prompt.footer.status",
      render: () => {
        const left = peakLeft(now())
        if (left === null) return null
        const hours = Math.floor(left / 60)
        const mins = left % 60
        return (
          <text fg={ctx.theme.text.warning}>
            {`DEEPSEEK PEAK · ещё ${hours ? `${hours} ч ` : ""}${mins} мин`}
          </text>
        )
      },
    })

    return () => clearInterval(timer)
  },
})
