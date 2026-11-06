# free-deepseek-api — прокси к веб-чату DeepSeek

Локальный OpenAI-совместимый прокси к chat.deepseek.com через отдельный
профиль Chromium с залогиненным аккаунтом. Слушает только 127.0.0.1:9655.
Основной потребитель — opencode (провайдер `free-deepseek`,
см. `modules/home/opencode/`).

Вручную прокси запускать не нужно: systemd-user юнит `free-deepseek-api`
поднимается при загрузке (linger включён), падение перезапускается сам.

## Как пользоваться

В opencode выберите модель `free-deepseek/deepseek-chat` (есть также
`deepseek-reasoner`, `deepseek-chat-search`, `deepseek-reasoner-search`,
`deepseek-vision`) и работайте как обычно.

Каждый чат opencode — отдельный диалог в веб-чате DeepSeek: новый чат
не помнит предыдущие, продолжение пишется только в свой диалог.

## Обслуживание

Вход в DeepSeek — разово, а также когда снова просят авторизацию:

    free-deepseek-api-auth                         # откроется Chromium
    systemctl --user restart free-deepseek-api

Диагностика:

    systemctl --user status free-deepseek-api
    curl -s 127.0.0.1:9655/readyz                  # готовность и аккаунты
    free-deepseek-api-auth --status                # статус файла сессии
    free-deepseek-api-doctor [--offline]           # auth + endpoints DeepSeek
    curl -s 127.0.0.1:9655/v1/sessions             # живые диалоги-агенты
    curl -s -X POST '127.0.0.1:9655/reset-session?agent=all'   # сбросить их

Обновление версий (пин + подтяжка, как у opencode):

    bash modules/apps/free-deepseek-api/update-check.sh   # показать разницу
    bash modules/home/opencode/update-check.sh            # то же для opencode
    # с --apply записывается pin.json, дальше пересборка и переключение

## Как это работает

    opencode ─ provider free-deepseek ─ HTTP ─> FreeDeepseekAPI
        │   плагин: x-agent-session=<id>           │ 127.0.0.1:9655
        │                                          ├─ Chromium-профиль
        └─ сессия = отдельный диалог               └─ cookies DeepSeek
                                                       ↓
                                                 chat.deepseek.com

- Плагин `modules/home/opencode/assets/plugins/free-deepseek-sessions.js`
  на каждый запрос к прокси ставит заголовок `x-agent-session`: id сессии
  для основного диалога и `<id>~title|compaction|generate` — для служебных
  запросов. Прокси по заголовку ведёт отдельного агента (диалог).
- Без заголовка локальные клиенты без ключа сваливались в один общий
  диалог, и новый чат opencode продолжал старый.
- Файл сессии DeepSeek (`~/.config/free-deepseek-api/deepseek-auth.json`)
  и Chrome-профиль (`~/.cache/free-deepseek-api/chrome-profile`) — секреты
  вне git; Nix их не создаёт и не трогает.

## Ограничения

- Прокси эмулирует API поверх веб-чата (в т.ч. tool calling промптом) —
  он хрупкий: обновление версии обязательно прогонять через update-check
  и проверки.
- Промпт обрезается до 1 200 000 символов (`DEEPSEEK_MAX_PROMPT_CHARS`).
- Пул из 6 аккаунтов DeepSeek (`DEEPSEEK_AUTH_PATH` в `default.nix`): при 401/403/429 прокси переключается на следующий готовый.

## Файлы модуля

- `package.nix` — упаковка исходников по `pin.json` (обёртки node/chromium)
- `default.nix` — systemd-user юнит и подключение к home-manager
- `pin.json`, `update-check.sh` — закреплённая версия и её подтяжка
