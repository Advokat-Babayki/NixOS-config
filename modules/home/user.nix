# Домашний каталог пользователя под управлением Home Manager.
#
# Точка входа для всего, что живёт в ~/.config и ~/.local.

{
  lib,
  config,
  pkgs,
  unstablePkgs,
  ...
}:

{
  imports = [
    ./packages.nix
    ./git.nix
    ./fish.nix
    ./kitty.nix
    ./alacritty.nix
    # Пользовательские службы: syncthing.
    ./sync.nix
    # Голосовой ввод: Speech Note (Flatpak из Flathub).
    ./speech-note.nix
    # Глобальный промпт opencode.
    ./opencode.nix
    # Оформление и поведение Plasma, перенесённые с CachyOS.
    ../desktop/plasma
  ];

  home.username = "advokat_babayki";
  home.homeDirectory = "/home/advokat_babayki";
  # Версия формата конфигов. Ставится один раз, потом не меняется.
  home.stateVersion = "26.05";

  # Локаль задаётся системными опциями i18n.* (hosts/thinkpad/locale.nix):
  # home.locale у Home Manager не существует. Здесь только переменные
  # окружения пользователя.
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    # Тема Qt-приложений (kitty/alacritty задают тему сами).
    QT_QPA_PLATFORMTHEME = "breeze";
    GTK_THEME = "breeze";
  };
}