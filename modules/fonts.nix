# Шрифты.
#
# Заменяет пакеты ttf-*, noto-*, awesome-terminal-fonts из CachyOS.
# JetBrainsMono Nerd Font обязателен: в конфигах kitty, alacritty и
# fish-промпте используются иконки Unicode из этого шрифта (modules/home).

{
  lib,
  config,
  pkgs,
  ...
}:

{
  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans # китайский/японский/корейский — нужен для CJK-текста
    noto-fonts-color-emoji # эмодзи в мессенджерах и консоли
    nerd-fonts.jetbrains-mono # иконки в промпте fish, конфигах терминалов

    # Шрифты MS: без них .docx из вуза и офиса открывается чужими
    # начертаниями — WordCraft подставляет Source Serif вместо Times New
    # Roman, и вёрстка курсовой (ГОСТ, Times New Roman 14) съезжает.
    # corefonts — Times New Roman, Arial, Courier New, Georgia, Verdana;
    # vista-fonts — Calibri, Cambria, Consolas (темы Word 2007+).
    corefonts
    vista-fonts
  ];

  # Fontconfig подхватывает шрифты из /run/current-system/sw/share/fonts,
  # который монтируется через этот модуль. Без него шрифты не видны.
  fonts.fontconfig.enable = true;

  # Кэш 32-битных шрифтов: нужен для игр и Wine.
  fonts.fontconfig.cache32Bit = true;
}
