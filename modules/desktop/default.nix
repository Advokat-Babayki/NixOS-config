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

  # ---- KdeConnect: не ставится (связь с телефоном — через bluetooth,
  # jmtpfs, scrcpy). programs.kdeconnect не включается.

  # ---- Автозапуск и обновления ----
  # Plasma обновляет себя через packagekit; без него пользователь должен
  # обновлять систему вручную через nixos-rebuild.
  services.packagekit.enable = true;
}
