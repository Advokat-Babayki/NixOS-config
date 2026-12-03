# Niri: вторая сессия рядом с Plasma.
#
# Сессию в SDDM добавляет programs.niri; KDE остаётся сессией по умолчанию.
# Пользовательская оболочка (config.kdl, waybar и т.д.) — в modules/home/niri.nix.

{
  lib,
  pkgs,
  ...
}:

{
  programs.niri = {
    enable = true;
    # Файловый chooser отдаём gtk-порталу: Dolphin уже есть, Nautilus не нужен.
    useNautilus = false;
  };

  # programs.niri по умолчанию включает gnome-keyring. В Plasma пароли
  # Chromium и KDE-приложений уже лежат в KWallet, а второй Secret Service
  # перехватил бы org.freedesktop.secrets. KWallet разблокируется PAM при
  # входе через SDDM (login.kwallet включает plasma6), поэтому оставляем
  # только его.
  services.gnome.gnome-keyring.enable = lib.mkForce false;
  xdg.portal.config.niri."org.freedesktop.impl.portal.Secret" = lib.mkForce "kwallet";

  security.pam.services.hyprlock = { };

  # SwayOSD меняет яркость через brightnessctl; правила udev и D-Bus
  # нужны, чтобы это работало без root.
  services.udev.packages = [ pkgs.swayosd ];
  services.dbus.packages = [ pkgs.swayosd ];

  environment.systemPackages = with pkgs; [
    xwayland-satellite
    waybar
    fuzzel
    mako
    swaybg
    swayidle
    hyprlock
    swayosd
    cliphist
    wl-clipboard
    kdePackages.polkit-kde-agent-1
  ];
}
