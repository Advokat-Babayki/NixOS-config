# Фоновые службы хоста: сеть, контейнеры, обслуживание.
#
# Профили питания вынесены в tuned.nix, память и своп — в
# modules/memory.nix, пользовательские службы (syncthing) — в
# modules/home/sync.nix. Здесь только то, что больше нигде не описано.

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
  #
  # Раз в неделю (дефолт systemd) для этого ноутбука мало: при работающем
  # Plasma, вручную смонтированном старом пуле ZFS и постоянной записи
  # в кэш свободных блоков накапливается быстрее, чем trim их возвращает.
  # Раз в сутки — безопасная частота, накладные расходы незаметны.
  # На / и /home дополнительно включён async discard, так что ручной trim
  # работает как страховка, а не как основной механизм.
  services.fstrim.enable = true;
  services.fstrim.interval = "daily";

  # ---- Приоритеты процессов ----
  # Демон — ananicy-cpp с правилами ananicy-rules-cachyos. Модуль
  # называет юнит ananicy-cpp, когда задан этот пакет.
  services.ananicy = {
    enable = true;
    package = pkgs.ananicy-cpp;
    rulesProvider = pkgs.ananicy-rules-cachyos;
  };

  # ---- Flatpak: нужен Speech Note (ставится через flatpak --user,
  # см. modules/home/speech-note.nix) ----
  services.flatpak.enable = true;

  # Синхронизация файлов (syncthing) намеренно не здесь: это
  # пользовательский сервис, он описан в modules/home/sync.nix.
  # Синхронизацию времени обслуживает systemd-timesyncd, он включён
  # по умолчанию.

  # ---- Логирование ----
  # journald включается по умолчанию и не имеет опции enable.
  # Объём ограничен, чтобы логи не забивали диск за год.
  services.journald.extraConfig = ''
    SystemMaxUse=2G
    MaxRetentionSecs=1month
  '';
}
