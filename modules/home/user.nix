# Конфигурация пользователя advokat_babayki под управлением Home Manager.

{
  lib,
  config,
  pkgs,
  unstablePkgs,
  ...
}:

{
  imports = [
    ./git.nix
    ./fish.nix
    ./kitty.nix
    ./alacritty.nix
    # Пользовательские службы: syncthing.
    ./sync.nix
    # Голосовой ввод: faster-whisper + вставка текста по Ctrl+Alt+Z.
    ./voice-typing.nix
    # Глобальный промпт opencode.
    ./opencode.nix
    # Оформление и поведение Plasma, перенесённые с CachyOS.
    ../desktop/kde.nix
  ];

  home.username = "advokat_babayki";
  home.homeDirectory = "/home/advokat_babayki";
  # Версия формата конфигов. Ставится один раз, потом не меняется.
  home.stateVersion = "26.05";

  # ---- Локаль и тема ----
  # home.locale не существует в Home Manager: локаль задаётся
  # системными опциями i18n.* (hosts/thinkpad/default.nix).
  # Здесь только переменные окружения пользователя.
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    # Тема Qt-приложений (kitty/alacritty задают тему сами).
    QT_QPA_PLATFORMTHEME = "breeze";
    GTK_THEME = "breeze";
  };

  # ---- Пакеты, доступные только пользователю ----
  # Системные остаются в hosts/thinkpad/packages.nix. Сюда — только то,
  # что нужно лично тебе, а не всей системе.
  home.packages = [
    unstablePkgs.opencode
  ];
}
