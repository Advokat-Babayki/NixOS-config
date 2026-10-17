// Изоляция чатов DeepSeek между сеансами opencode.
//
// FreeDeepseekAPI выбирает переиспользуемый чат по заголовку x-agent-session
// (затем по полям session / user), а для локальных клиентов без ключа сваливает
// всё в один общий агент — из-за этого новый сеанс opencode продолжал старый
// диалог в том же чате DeepSeek.
//
// Хук на каждый HTTP-запрос к прокси выставляет
//   x-agent-session = "<sessionID>"          — основной диалог,
//   x-agent-session = "<sessionID>~<kind>"   — служебные запросы (title,
// compaction, generate), чтобы генерация заголовка или сжатие не сбивали
// контекст основного чата.
//
// Форма — по документации v2 (Plugin.define + session hooks).
// Привязка по URL прокси, а не по providerID: адрес 127.0.0.1:9655 уникален,
// и проверка не зависит от того, что рантайм передаёт в аргументах хука.

import { Plugin } from "@opencode/plugin";

const PROXY_PREFIX = "http://127.0.0.1:9655/";

export default Plugin.define({
  id: "free-deepseek-sessions",
  async setup(ctx) {
    await ctx.session.hook("http.request", (event) => {
      const request = event?.request;
      const url = typeof request?.url === "string" ? request.url : "";
      if (!request?.headers || !url.startsWith(PROXY_PREFIX)) return;
      const suffix = !event.kind || event.kind === "primary" ? "" : `~${event.kind}`;
      request.headers.set("x-agent-session", `${event.sessionID}${suffix}`);
    });
  },
});
