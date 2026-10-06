# Синхронизация файлов: Syncthing.
#
# Сервис пользовательский, а не системный: конфиг, ключи и папки
# Syncthing'а лежат в домашнем каталоге и в git не входят. Модуль
# services.syncthing из nixpkgs для этого не годится — он поднимает
# демона от отдельного пользователя с конфигом в /var/lib/syncthing,
# и ~/NAS он не увидит.
#
# Юнит собирается здесь, в ~/.config/systemd/user/, и перекрывает
# пакетный из ${pkgs.syncthing}/share/systemd/user/ — тот systemd
# находит по путям XDG_DATA_DIRS, а ~/.config/systemd/user приоритетнее.
# Поэтому ExecStart и харденинг продублированы из пакетного юнита:
# иначе они бы просто потерялись.
#
# Конфиг Syncthing (папки, Device ID, ключи) намеренно не хранится
# в репозитории: на старой системе их было четыре с разными Device ID,
# чистый старт надёжнее переноса. Инициализируется заново, как новое
# устройство, через GUI на http://127.0.0.1:8384.

# Имя пользователя — то же, что в modules/home/default.nix
# (home-manager.users.advokat_babayki); нового источника нет.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  environment.systemPackages = [ pkgs.syncthing ];

  home-manager.users.advokat_babayki.systemd.user.services.syncthing = {
    Unit = {
      Description = "Syncthing - Open Source Continuous File Synchronization";
      Documentation = "man:syncthing(1)";
      # Без сети синхронизировать нечего; сеть поднимает NetworkManager.
      After = [ "network.target" ];
    };

    Service = {
      ExecStart = "${lib.getExe pkgs.syncthing} serve --no-browser --no-restart";
      Restart = "on-failure";
      RestartSec = 1;
      # 3 и 4 — штатные коды завершения при обновлении и остановке.
      SuccessExitStatus = [
        3
        4
      ];
      RestartForceExitStatus = [
        3
        4
      ];
      # Харденинг из пакетного юнита syncthing-2.1.3.
      MemoryDenyWriteExecute = true;
      NoNewPrivileges = true;
      ProtectControlGroups = true;
      ProtectHostname = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
    };

    # Автозапуск вместе с пользовательской сессией. Дополнительно
    # включён linger (modules/home/default.nix), чтобы сервис поднялся
    # ещё до входа в Plasma.
    Install.WantedBy = [ "default.target" ];
  };
}
