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
          "DEEPSEEK_AUTH_PATH=%h/.config/free-deepseek-api/deepseek-auth.json"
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
