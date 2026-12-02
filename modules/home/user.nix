# Домашний каталог пользователя под управлением Home Manager.
#
# Точка входа для всего, что живёт в ~/.config и ~/.local.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  imports = [
    ./git.nix
    ./vim.nix
    ./kitty.nix
    ./alacritty.nix
    # Голосовой ввод: Speech Note (Flatpak из Flathub).
    ./speech-note.nix
    # Голосовой ввод: Hex (локальная диктовка, флейк anoma.ly/hex).
    ./hex.nix
    # Глобальный промпт opencode.
    ./opencode
    # Минимальный агент pi для локальной модели.
    ./pi.nix
    # Симлинки шрифтов для WordCraft (он не читает fontconfig).
    ./fonts.nix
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
    # Тема GTK-приложений: тёмный Breeze, в пару к тёмной Plasma
    # (BreezeDark). LibreOffice-fresh собран без kdeIntegration и идёт
    # через VCL gtk3, поэтому светлый breeze держал его светлым вопреки
    # внутренней тёмной схеме.
    GTK_THEME = "Breeze-Dark";
  };
}