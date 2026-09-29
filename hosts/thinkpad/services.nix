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
  #
  # Раз в неделю (дефолт systemd) для этого ноутбука мало: при работающем
  # Plasma, вручную смонтированном старом пуле ZFS и постоянной записи
  # в кэш свободных блоков накапливается быстрее, чем trim их возвращает.
  # Раз в сутки — безопасная частота, накладные расходы незаметны.
  # На / и /home дополнительно включён async discard, так что ручной trim
  # работает как страховка, а не как основной механизм.
  services.fstrim.enable = true;
  services.fstrim.interval = "daily";

  # ---- Профили энергопотребления ----
  # Раньше здесь стоял tuned с активным профилем "powersave" — то есть
  # ЭКОНОМИЧНЫЙ профиль на ноутбуке, включённом в розетку. Для рабочей
  # машины это неверно. В CachyOS этим занимается power-profiles-daemon,
  # который сам переключает профиль по факту питания: "performance" на
  # AC, "power-saver" на батарее.
  #
  # Второй момент: tuned конфликтует с power-profiles-daemon (юнит
  # power-profiles-daemon.service в Conflicts=, проверено в
  # systemctl cat tuned.service), поэтому включаем только один.
  # Для power-profiles-daemon это ещё и правильнее: после включения
  # amd_pstate=active (hosts/thinkpad/hardware.nix) управление частотой
  # идёт через EPP, который поддерживает именно PPD, а tuned поверх
  # acpi-cpufreq/EPP почти ничего не мог.
  services.power-profiles-daemon.enable = true;

  # ---- Аварийное завершение при нехватке памяти ----
  # Настройки живут в modules/memory.nix вместе с zram: там же решено,
  # с какого порога earlyoom вмешивается и кого он не трогает.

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
