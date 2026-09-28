# Alacritty: второй терминал (конфиг перенесён с CachyOS, тема WhiteOnBlack).
#
# В Home Manager модуль alacritty принимает свободный TOML через опцию
# settings, а не вложенные опции cursor/window/font. Поэтому конфиг
# записан в его исходной форме.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  programs.alacritty = {
    enable = true;

    # settings = встроенный TOML, который попадёт в alacritty.toml
    settings = {
      font = {
        normal = {
          family = "JetBrainsMono Nerd Font";
          style = "Regular";
        };
        bold = {
          family = "JetBrainsMono Nerd Font";
          style = "Bold";
        };
        size = 10.0;
        offset = {
          x = 0;
          y = -2;
        };
      };

      colors = {
        primary = {
          background = "#000000";
          foreground = "#ffffff";
        };
        cursor = {
          text = "#1b1e20";
          cursor = "#ffffff";
        };
        normal = {
          black = "#1b1e20";
          red = "#ff5454";
          green = "#54ff54";
          yellow = "#ffff54";
          blue = "#5454ff";
          magenta = "#ff54ff";
          cyan = "#54ffff";
          white = "#ffffff";
        };
        bright = {
          black = "#686868";
          red = "#ff8484";
          green = "#84ff84";
          yellow = "#ffff84";
          blue = "#8484ff";
          magenta = "#ff84ff";
          cyan = "#84ffff";
          white = "#ffffff";
        };
      };

      window = {
        opacity = 0.5;
        # Прямоугольные углы: рамка не нужна под Plasma.
        decorations = "buttonless";
        dynamicTitle = true;
        padding = {
          x = 12;
          y = 12;
        };
      };

      cursor = {
        style = "Block";
        blinking = "Always";
        blinkInterval = 500;
      };

      # Копирование и вставка мышью
      keybind = {
        "Control+Shift+C" = "Copy";
        "Control+Shift+V" = "Paste";
      };

      shell = {
        program = "${pkgs.fish}/bin/fish";
      };
    };
  };
}
