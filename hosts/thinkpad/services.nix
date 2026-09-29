# Фоновые службы хоста.
#
# Соответствует списку systemctl units, включённых в CachyOS до миграции
# (audit/services-system.txt из истории репозитория).

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- SSH: доступ к машине по сети ----
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = true;
    };
    openFirewall = true;
  };

  # ---- Tailscale: VPN для доступа к хосту извне ----
  services.tailscale.enable = true;

  # ---- Docker ----
  virtualisation.docker.enable = true;

  # ---- Avahi: обнаружение устройств в локальной сети ----
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  # ---- Обслуживание файловой системы ----
  # btrfs требует периодического trim на SSD, иначе деградирует скорость.
  services.fstrim.enable = true;

  # ---- Планировщик приоритетов CPU (заменяет CachyOS chwd) ----
  # tuned-ppd в 26.05 живёт в отдельном модуле services.power-profiles-daemon.
  # Включаем только tuned: два профилировщика одновременно конфликтуют.
  services.tuned.enable = true;

  # ---- Аварийное завершение при нехватке памяти ----
  # С 8 ГБ RAM и включённым свопом это полезно: вытесняет холодные
  # процессы раньше, чем OOM killer убьёт что-то важное.
  services.earlyoom.enable = true;

  # ---- Приоритеты процессов (заменяет ananicy-cpp.service) ----
  services.ananicy.enable = true;

  # ---- Синхронизация файлов (syncthing) ----
  # Пользовательский сервис, не системный: он описан в модуле Home Manager
  # modules/home/sync.nix и стартует вместе с пользовательской сессией
  # (linger включён в modules/home/default.nix). Здесь только намёк,
  # чтобы не искать юнит в hosts/.

  # ---- Синхронизацию времени ----
  # systemd-timesyncd включён по умолчанию и обслуживает NTP сам.

  # ---- Логирование ----
  # journald включается по умолчанию и не имеет опции enable.
  # Ограничиваем объём логов, чтобы не забивать диск (в корне
  # 883 ГБ свободно, но за год логи могут занять заметное место).
  services.journald.extraConfig = ''
    SystemMaxUse=2G
    MaxRetentionSecs=1month
  '';
}
