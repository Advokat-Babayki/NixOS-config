# FreeDeepseekAPI: локальный OpenAI-совместимый прокси к веб-чату DeepSeek
# (chat.deepseek.com через залогиненный аккаунт в отдельном профиле Chromium).
# Слушает только 127.0.0.1:9655; основной потребитель — opencode
# (провайдер free-deepseek, modules/home/opencode/default.nix).
#
# Сервис пользовательский, как syncthing: файл сессии DeepSeek — секрет
# в ~/.config, Chrome-профиль логина — состояние в ~/.cache. Nix их не
# создаёт и не трогает; в git они не попадают.
#
# Разовая настройка после первого rebuild:
#   free-deepseek-api-auth             — войти в DeepSeek в открывшемся Chromium
#   systemctl --user restart free-deepseek-api
# Протухла сессия или пошли 401/403 — те же две команды.
#
# Пул аккаунтов: DEEPSEEK_AUTH_PATH — список файлов через запятую
# (authFiles ниже). Каждый следующий аккаунт логинится в СВОЙ профиль
# Chromium: иначе браузер переиспользует сессию первого, а auth при
# повторном логине удалит чужой профиль.
#   DEEPSEEK_AUTH_PATH=%h/.config/free-deepseek-api/accounts/02-backup.json \
#   DEEPSEEK_CHROME_PROFILE=%h/.cache/free-deepseek-api/chrome-profile-2 \
#   free-deepseek-api-auth --login
# Номер профиля и файла у каждого аккаунта свой; плодить их без нужды
# не стоит — все сессии идут с одного IP.
#
# Автозапуск при загрузке: linger включён в modules/home/account.nix,
# поэтому юнит поднимается до входа в Plasma и живёт фоном.
#
# MemoryDenyWriteExecute не ставится (в syncthing он есть): V8 в Node
# компилирует JIT и ему нужны страницы, доступные на запись и исполнение.

{
  lib,
  pkgs,
  ...
}:

let
  free-deepseek-api = pkgs.callPackage ./package.nix { };

  # Порядок задаёт account_1..N в /health. Первый файл — тот, который
  # обновляет `free-deepseek-api-auth` без переменных.
  authFiles = [
    "%h/.config/free-deepseek-api/deepseek-auth.json"
    "%h/.config/free-deepseek-api/accounts/02-backup.json"
    "%h/.config/free-deepseek-api/accounts/03-backup-2.json"
    "%h/.config/free-deepseek-api/accounts/04-backup-3.json"
    "%h/.config/free-deepseek-api/accounts/05-backup-4.json"
    "%h/.config/free-deepseek-api/accounts/06-backup-5.json"
  ];
in
{
  home-manager.users.advokat_babayki = {
    home.packages = [ free-deepseek-api ];

    systemd.user.services.free-deepseek-api = {
      Unit = {
        Description = "FreeDeepseekAPI - локальный прокси к веб-чату DeepSeek";
        # Без сети прокси бесполезен; сеть поднимает NetworkManager.
        After = [ "network.target" ];
      };

      Service = {
        ExecStart = lib.getExe free-deepseek-api;
        # Умолчания сервера зафиксированы явно: .env рядом с кодом нет
        # (store только для чтения), настройки идут через окружение.
        Environment = [
          "NON_INTERACTIVE=1"
          "HOST=127.0.0.1"
          "PORT=9655"
          # Список, а не каталог: первый файл — тот, который обновляет
          # интерактивный free-deepseek-api-auth по умолчанию.
          "DEEPSEEK_AUTH_PATH=${lib.concatStringsSep "," authFiles}"
          # Второй внутренний ремонт tool-call'а: без него прокси отдаёт 502,
          # и клиент ждёт 30 с перед повтором. Сырые падения — для диагностики.
          "DEEPSEEK_TOOL_REPAIRS=2"
          "DEEPSEEK_CAPTURE_MALFORMED=%h/.local/state/free-deepseek-api/malformed.jsonl"
          # Проверено на тестовом инстансе 2026-10-23: веб-чат принимает
          # плотный промпт 2.5M символов, а на 3M отвечает «Достигнут предел
          # длины». 1.2M — запас под compaction OpenCode при context=256k
          # (фактический compaction-промпт был ~0.83M символов).
          "DEEPSEEK_MAX_PROMPT_CHARS=1200000"
          "DEEPSEEK_MAX_SESSION_CHARS=2000000"
          # Большой compaction-промпт иногда не отдаёт первый байт за 60 с;
          # старый дефолт рвал сжатие и оставлял клиент без ответа.
          "DEEPSEEK_FETCH_TIMEOUT_MS=180000"
          "DEEPSEEK_REQUEST_DEADLINE_MS=300000"
        ];
        Restart = "on-failure";
        RestartSec = 2;
        # Харденинг из пакетного юнита syncthing, кроме
        # MemoryDenyWriteExecute (см. шапку файла).
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectControlGroups = true;
        ProtectHostname = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
      };

      Install.WantedBy = [ "default.target" ];
    };
  };
}
