# Рабочая среда: Plasma 6 на Wayland + SDDM.
#
# services.xserver НЕ включается: он конфликтует с Plasma 6 Wayland
# и тянет лишнюю X-инициализацию. XWayland подключается автоматически
# модулем hardware.graphics.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- Менеджер входа ----
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };

  # ---- Plasma 6 ----
  services.desktopManager.plasma6.enable = true;

  # ---- Bluetooth: KDE-обёртка bluedevil + системный bluetoothd ----
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # ---- KdeConnect: интеграция с телефоном ----
  # В 26.05 отдельного пакета pkgs.kdeconnect нет: CLI-часть встроена
  # в модуль hardware.bluetooth, GUI-часть это kdePackages.kdeconnect-kde,
  # который подключается через kdePackages в packages.nix. Отдельной
  # опции services.kdeconnect в nixpkgs 26.05 не существует.

  # ---- Автозапуск и обновления ----
  # Plasma обновляет себя через packagekit; без него пользователь должен
  # обновлять систему вручную через nixos-rebuild.
  services.packagekit.enable = true;
}
