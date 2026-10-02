# Профили энергопотребления: tuned-ppd вместо power-profiles-daemon.
#
# На хосте это единственный способ управлять governor'ом, см. пояснения
# ниже. Переключатель профиля в Plasma ходит в D-Bus по имени
# org.freedesktop.UPower.PowerProfiles.

{
  lib,
  config,
  pkgs,
  ...
}:

{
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
  # (tuned/ppd/config.py, проверка "Duplicate profile mapping"). На батарее
  # "Сбалансированный" маппится на экономию, а сам PPD-профиль
  # "power-saver" там же остаётся — им нужны два разных имени.
  services.tuned = {
    enable = true;
    # tuned-ppd: владеет именем org.freedesktop.UPower.PowerProfiles.
    # Включается по умолчанию, но задано явно — от этого зависит ползунок.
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

  # UPower — то, чем Plasma показывает оставшийся заряд.
  services.upower.enable = true;
}