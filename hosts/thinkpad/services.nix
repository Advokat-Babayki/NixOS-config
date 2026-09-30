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
  # Переключатель профиля в Plasma (Системные настройки -> Питание и батарея)
  # ходит в D-Bus по имени org.freedesktop.UPower.PowerProfiles. На CachyOS
  # это имя занимал tuned-ppd из пакета tuned, а не сам power-profiles-daemon
  # (в fish_history старой системы: paru -S tuned tuned-ppd + systemctl
  # enable --now tuned tuned-ppd). Отсюда и решение ниже.
  #
  # power-profiles-daemon здесь включить нельзя:
  #   - модуль nixpkgs НЕ добавляет wantedBy, а пакет не содержит udev-правила
  #     60-power-profiles-daemon.rules, поэтому демон не стартует ни при
  #     загрузке, ни по событию питания (проверено: is-enabled -> linked,
  #     active: inactive, симлинка в graphical.target.wants отсутствует);
  #   - даже запущенный демон не даст профилей: PPD 0.30 умеет только
  #     intel_pstate, amd_pstate и ACPI platform_profile. Здесь процессор
  #     family 17h model 0x18 без CPPC, поэтому amd_pstate ядро не грузит
  #     (drivers/cpufreq/amd-pstate.c: x86_model < 0x30 -> -EOPNOTSUPP,
  #     сообщение через pr_debug_once, в journal его нет), а
  #     /sys/firmware/acpi/platform_profile отсутствует.
  #
  # tuned-ppd тот же интерфейс реализует поверх tuned, поэтому ползунок в
  # Plasma снова живой, а переключение реально меняет governor acpi-cpufreq.
  # Свой профиль включать в services.power-profiles-daemon.enable нельзя:
  # модуль tuned имеет assertion на его отсутствие.
  #
  # Профили ниже свои, а не стоковые tuned: стоковые работают через
  # energy_performance_preference (EPP), которого на acpi-cpufreq нет, и
  # процилировались бы в никуда. governor= с "|" означает "взять первый
  # доступный": на этой машине доступны только performance и schedutil.
  #
  # Профиля thinkpad-battery отдельный от thinkpad-powersave не из вкуса,
  # а из требования tuned: маппинг PPD->tuned должен быть инъективным
  # (tuned/ppd/config.py, проверка "Duplicate profile mapping"), то есть
  # один и тот же профиль tuned нельзя отдать двум PPD-профилям. А так как
  # на батарее "Сбалансированный" маппится на экономию, а сам PPD-профиль
  # "power-saver" там же остаётся, им нужны два разных имени.
  services.tuned = {
    enable = true;
    # tuned-ppd: владеет именем org.freedesktop.UPower.PowerProfiles.
    # Включается по умолчанию, но задаю явно — от этого зависит ползунок.
    ppdSupport = true;

    ppdSettings = {
      main.default = "balanced";
      # Само переключение розетка/батарея, как в CachyOS.
      main.battery_detection = true;
      profiles = {
        power-saver = "thinkpad-powersave";
        balanced = "thinkpad-balanced";
        performance = "thinkpad-performance";
      };
      # Профиль для "Сбалансированный" на батарее.
      battery.balanced = "thinkpad-battery";
    };

    profiles = {
      thinkpad-powersave = {
        cpu.governor = "powersave|schedutil";
        cpu.boost = 0;
      };
      thinkpad-battery = {
        cpu.governor = "powersave|schedutil";
        cpu.boost = 0;
      };
      thinkpad-balanced = {
        cpu.governor = "schedutil";
        cpu.boost = 1;
      };
      thinkpad-performance = {
        cpu.governor = "performance";
        cpu.boost = 1;
      };
    };
  };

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
