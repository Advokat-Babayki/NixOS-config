# kitty: терминал (конфиг перенесён с CachyOS, тема «Retro Cyberpunk»).
#
# В Home Manager kitty-конфиг пишется через опцию settings — свободный
# синтаксис kitty.conf. Поэтому здесь исходный формат kitty, а не TOML
# (в отличие от alacritty, который использует settings = TOML).

{
  lib,
  config,
  pkgs,
  ...
}:

{
  programs.kitty = {
    enable = true;

    # settings = встроенный kitty.conf
    settings = {
      # --- Шрифты ---
      font_family = "JetBrainsMono Nerd Font";
      bold_font = "JetBrainsMono Nerd Font Bold";
      italic_font = "JetBrainsMono Nerd Font Italic";
      font_size = "11.0";

      # --- Цвета: Retro Cyberpunk (совпадает с промптом fish) ---
      background = "#241b2f";
      foreground = "#ffffff";
      cursor = "#ff7edb";
      selection_background = "#493f5e";
      color0 = "#241b2f";
      color8 = "#493f5e";
      color1 = "#fe4450";
      color9 = "#ff7e79";
      color2 = "#72f1b8";
      color10 = "#adf7d1";
      color3 = "#fede5d";
      color11 = "#fef9a2";
      color4 = "#03edf9";
      color12 = "#67f4f1";
      color5 = "#ff7edb";
      color13 = "#fe4450";
      color6 = "#2fe2f9";
      color14 = "#9dffff";
      color7 = "#ffffff";
      color15 = "#b3b1ad";

      # --- Окно ---
      window_padding_width = "15";
      background_opacity = "0.85";
      # В kitty 0.48 background_blur принимает ЦЕЛОЕ число (0 или 1),
      # а не yes/no и не дробное значение — иначе ошибка парсинга
      # "invalid literal for int() with base 10".
      background_blur = "1";
      hide_window_decorations = "no";

      # --- Курсор и ввод ---
      enable_audio_bell = "no";
      cursor_blink = "no";
      cursor_trail = "3";
      # Безопасная вставка многострочного текста
      paste_actions = "replace-dangerous-control-codes,confirm-if-large";
      # Закрытие окна без подтверждения
      confirm_os_window_close = "0";
    };
  };
}
