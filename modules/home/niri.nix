# Niri: пользовательская оболочка.
#
# Конфиги niri/waybar/fuzzel/mako/hyprlock только читаются, поэтому
# xdg.configFile может держать их в store. Скрипты тоже лежат в store:
# niri и waybar запускают их по абсолютному пути.
#
# Plasma остаётся нетронутой: этот модуль ничего не пишет в её конфиги.

{
  lib,
  pkgs,
  ...
}:

let
  wallpaper = ../desktop/sddm/assets/dot-hands.jpg;

  # polkit-агент KDE лежит в libexec, а не в PATH.
  polkitAgent =
    "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1";

  powerMenu = pkgs.writeShellScript "niri-power-menu" ''
    set -eu
    choice=$(printf '%s\n' 'Заблокировать' 'Выйти' 'Перезагрузить' 'Выключить' 'Сон' | fuzzel --dmenu --prompt 'Питание: ') || exit 0
    case "$choice" in
      'Заблокировать') exec hyprlock ;;
      'Выйти') exec niri msg action quit ;;
      'Перезагрузить') exec loginctl reboot ;;
      'Выключить') exec loginctl poweroff ;;
      'Сон') exec loginctl suspend ;;
    esac
  '';

  clipboardMenu = pkgs.writeShellScript "niri-clipboard" ''
    set -eu
    choice=$(cliphist list | fuzzel --dmenu --prompt 'Буфер: ') || exit 0
    [ -n "$choice" ] || exit 0
    printf '%s' "$choice" | cliphist decode | wl-copy
  '';

  # KDE показывает смену раскладки через OSD. У niri есть событие
  # KeyboardLayoutSwitched; слушаем его и показываем сообщение в SwayOSD.
  layoutOsd = pkgs.writeShellScript "niri-layout-osd" ''
    set -eu
    ${pkgs.niri}/bin/niri msg --json event-stream | while IFS= read -r event; do
      case "$event" in
        *'"KeyboardLayoutSwitched"'*)
          name=$(${pkgs.niri}/bin/niri msg --json keyboard-layouts | ${pkgs.jq}/bin/jq -r '.names[.current_idx] // empty') || continue
          case "$name" in
            "English (US)") message="Английский (США)" ;;
            "Russian") message="Русский" ;;
            *) message="$name" ;;
          esac
          [ -n "$message" ] || continue
          ${pkgs.swayosd}/bin/swayosd-client --custom-message "$message" --custom-icon input-keyboard >/dev/null 2>&1 || true
          ;;
      esac
    done
  '';
in
{
  xdg.configFile."niri/config.kdl".text = ''
    // Niri: вторая сессия рядом с Plasma.
    // За базу взят default-config.kdl из niri 26.04.

    input {
        keyboard {
            xkb {
                layout "us,ru"
                options "grp:caps_toggle"
            }
        }

        // natural-scroll не включаем: в KDE (kcminputrc) он не задан.
        touchpad {
            tap
            // В kcminputrc у тачпада ScrollFactor=0.75.
            scroll-factor 0.75
        }

        // KDE: PointerAccelerationProfile=1, в libinput это flat (без
        // адаптивного ускорения). Niri по умолчанию ставит adaptive.
        mouse {
            accel-profile "flat"
            accel-speed 0.0
        }

        // KDE: у трекпоинта профиль 2 — adaptive, скорость 0.0.
        trackpoint {
            accel-profile "adaptive"
            accel-speed 0.0
        }
    }

    // KDE работает на 1920x1080 при 1.25; сохраняем тот же логический размер.
    output "eDP-1" {
        scale 1.25
    }

    layout {
        gaps 8
        center-focused-column "never"

        preset-column-widths {
            proportion 0.33333
            proportion 0.5
            proportion 0.66667
        }

        default-column-width { proportion 0.5; }

        focus-ring {
            width 2
            active-color "#3daee9"
            inactive-color "#31363b"
        }

        border {
            off
        }

        shadow {
            on
            softness 24
            spread 0
            offset x=0 y=4
            color "#00000066"
        }
    }

    // Firefox PiP не должен занимать колонку.
    window-rule {
        match app-id=r#"firefox$"# title="^Picture-in-Picture$"
        open-floating true
    }

    // Настройки KDE Connect удобнее отдельным окном.
    window-rule {
        match app-id=r#"^org\.kde\.kdeconnect"#
        open-floating true
    }

    screenshot-path "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"

    hotkey-overlay {
        skip-at-startup
    }

    // Эти переменные нужны Electron и Firefox, запущенным из niri.
    environment {
        NIXOS_OZONE_WL "1"
        MOZ_ENABLE_WAYLAND "1"
    }

    cursor {
        xcursor-theme "breeze_cursors"
        xcursor-size 24
    }

    spawn-at-startup "waybar"
    spawn-at-startup "swaybg" "-i" "${wallpaper}"
    spawn-at-startup "mako"
    spawn-at-startup "swayosd-server"
    spawn-at-startup "${layoutOsd}"
    spawn-at-startup "swayidle" "-w" "timeout" "300" "hyprlock" "timeout" "360" "niri msg action power-off-monitors" "before-sleep" "hyprlock"
    spawn-at-startup "kdeconnect-indicator"
    spawn-at-startup "${polkitAgent}"
    spawn-at-startup "wl-paste" "--type" "text" "--watch" "cliphist" "store"
    spawn-at-startup "wl-paste" "--type" "image" "--watch" "cliphist" "store"

    binds {
        // KDE: Meta+W — обзор. Meta+O оставлен родным для niri.
        Mod+W repeat=false { toggle-overview; }
        Mod+O repeat=false { toggle-overview; }

        // Терминал и лаунчер.
        Mod+Return repeat=false { spawn "kitty"; }
        Ctrl+Alt+T repeat=false { spawn "kitty"; }
        Mod+D repeat=false { spawn "fuzzel"; }

        // Закрыть окно: KDE-привычка Meta+Q и общий Alt+F4.
        Mod+Q repeat=false { close-window; }
        Alt+F4 repeat=false { close-window; }

        // KDE: Meta+L — блокировка.
        Mod+L repeat=false { spawn "hyprlock"; }

        // Caps Lock переключает раскладку через xkb; это дубль для KDE-привычки.
        Mod+Alt+K { switch-layout "next"; }
        Mod+Alt+L { switch-layout "prev"; }

        // Рабочие столы KDE на F1..F3 и цифры niri.
        Mod+1 { focus-workspace 1; }
        Mod+2 { focus-workspace 2; }
        Mod+3 { focus-workspace 3; }
        Mod+4 { focus-workspace 4; }
        Mod+5 { focus-workspace 5; }
        Mod+6 { focus-workspace 6; }
        Mod+7 { focus-workspace 7; }
        Mod+8 { focus-workspace 8; }
        Mod+9 { focus-workspace 9; }

        Mod+F1 { focus-workspace 1; }
        Mod+F2 { focus-workspace 2; }
        Mod+F3 { focus-workspace 3; }

        Mod+Ctrl+1 { move-column-to-workspace 1; }
        Mod+Ctrl+2 { move-column-to-workspace 2; }
        Mod+Ctrl+3 { move-column-to-workspace 3; }
        Mod+Ctrl+4 { move-column-to-workspace 4; }
        Mod+Ctrl+5 { move-column-to-workspace 5; }
        Mod+Ctrl+6 { move-column-to-workspace 6; }
        Mod+Ctrl+7 { move-column-to-workspace 7; }
        Mod+Ctrl+8 { move-column-to-workspace 8; }
        Mod+Ctrl+9 { move-column-to-workspace 9; }

        Mod+Shift+F1 { move-column-to-workspace 1; }
        Mod+Shift+F2 { move-column-to-workspace 2; }
        Mod+Shift+F3 { move-column-to-workspace 3; }

        // KDE: Meta+Ctrl+Left/Right — соседний рабочий стол.
        Mod+Ctrl+Left { focus-workspace-up; }
        Mod+Ctrl+Right { focus-workspace-down; }
        Mod+Page_Up { focus-workspace-up; }
        Mod+Page_Down { focus-workspace-down; }
        Mod+U { focus-workspace-down; }
        Mod+I { focus-workspace-up; }

        // Фокус и перенос окон.
        Mod+Left { focus-column-left; }
        Mod+Right { focus-column-right; }
        Mod+Up { focus-window-up; }
        Mod+Down { focus-window-down; }

        Mod+Shift+Left { move-column-left; }
        Mod+Shift+Right { move-column-right; }
        Mod+Shift+Up { move-window-up; }
        Mod+Shift+Down { move-window-down; }

        Mod+Ctrl+Up { move-window-up; }
        Mod+Ctrl+Down { move-window-down; }
        Mod+Ctrl+Page_Up { move-column-to-workspace-up; }
        Mod+Ctrl+Page_Down { move-column-to-workspace-down; }
        Mod+Ctrl+U { move-column-to-workspace-down; }
        Mod+Ctrl+I { move-column-to-workspace-up; }

        Mod+Shift+Page_Up { move-workspace-up; }
        Mod+Shift+Page_Down { move-workspace-down; }
        Mod+Shift+U { move-workspace-down; }
        Mod+Shift+I { move-workspace-up; }

        Mod+Home { focus-column-first; }
        Mod+End { focus-column-last; }
        Mod+Ctrl+Home { move-column-to-first; }
        Mod+Ctrl+End { move-column-to-last; }

        // Ширина, максимизация, плавающие окна.
        Mod+R { switch-preset-column-width; }
        Mod+Shift+R { switch-preset-column-width-back; }
        Mod+Ctrl+Shift+R { switch-preset-window-height; }
        Mod+Ctrl+R { reset-window-height; }
        Mod+F { maximize-column; }
        Mod+M { maximize-window-to-edges; }
        Mod+Shift+F { fullscreen-window; }
        Mod+Ctrl+F { expand-column-to-available-width; }
        Mod+C { center-column; }
        Mod+Ctrl+C { center-visible-columns; }
        Mod+Minus { set-column-width "-10%"; }
        Mod+Equal { set-column-width "+10%"; }
        Mod+Shift+Minus { set-window-height "-10%"; }
        Mod+Shift+Equal { set-window-height "+10%"; }
        Mod+V { toggle-window-floating; }
        Mod+Shift+V { switch-focus-between-floating-and-tiling; }

        Mod+BracketLeft { consume-or-expel-window-left; }
        Mod+BracketRight { consume-or-expel-window-right; }
        Mod+Comma { consume-window-into-column; }
        Mod+Period { expel-window-from-column; }

        // Буфер обмена и питание.
        Mod+Alt+V repeat=false { spawn "${clipboardMenu}"; }
        Ctrl+Alt+Delete repeat=false { spawn "${powerMenu}"; }

        // Скриншоты: как в KDE — Print, Shift+Print, Alt+Print.
        Print { screenshot; }
        Shift+Print { screenshot-screen; }
        Alt+Print { screenshot-window; }

        // Громкость, яркость и медиа: OSD как в KDE.
        XF86AudioRaiseVolume allow-when-locked=true { spawn "swayosd-client" "--output-volume" "raise"; }
        XF86AudioLowerVolume allow-when-locked=true { spawn "swayosd-client" "--output-volume" "lower"; }
        XF86AudioMute allow-when-locked=true { spawn "swayosd-client" "--output-volume" "mute-toggle"; }
        XF86AudioMicMute allow-when-locked=true { spawn "swayosd-client" "--input-volume" "mute-toggle"; }
        XF86MonBrightnessUp allow-when-locked=true { spawn "swayosd-client" "--brightness" "raise"; }
        XF86MonBrightnessDown allow-when-locked=true { spawn "swayosd-client" "--brightness" "lower"; }
        XF86AudioPlay allow-when-locked=true { spawn "swayosd-client" "--playerctl" "play-pause"; }
        XF86AudioStop allow-when-locked=true { spawn "swayosd-client" "--playerctl" "stop"; }
        XF86AudioPrev allow-when-locked=true { spawn "swayosd-client" "--playerctl" "prev"; }
        XF86AudioNext allow-when-locked=true { spawn "swayosd-client" "--playerctl" "next"; }

        // Колесо мыши по воркспейсам и колонкам.
        Mod+WheelScrollDown cooldown-ms=150 { focus-workspace-down; }
        Mod+WheelScrollUp cooldown-ms=150 { focus-workspace-up; }
        Mod+Ctrl+WheelScrollDown cooldown-ms=150 { move-column-to-workspace-down; }
        Mod+Ctrl+WheelScrollUp cooldown-ms=150 { move-column-to-workspace-up; }
        Mod+WheelScrollRight { focus-column-right; }
        Mod+WheelScrollLeft { focus-column-left; }

        Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
        Mod+Shift+P { power-off-monitors; }
        Mod+Shift+Slash { show-hotkey-overlay; }
        Mod+Shift+E { quit; }
    }
  '';

  xdg.configFile."waybar/config.jsonc".text = ''
    {
      "layer": "top",
      "position": "bottom",
      "height": 40,
      "spacing": 6,
      "modules-left": ["niri/workspaces", "niri/window"],
      "modules-center": ["clock"],
      "modules-right": ["niri/language", "tray", "pulseaudio", "network", "bluetooth", "battery", "custom/power"],

      "niri/workspaces": {
        "format": "{index}",
        "all-outputs": true
      },
      "niri/window": {
        "format": "{title}",
        "separate-outputs": true
      },
      "niri/language": {
        "format": "{short}",
        "format-us": "EN",
        "format-ru": "RU"
      },
      "clock": {
        "format": "{:%H:%M  %a %d.%m}",
        "tooltip-format": "{:%A, %d %B %Y}"
      },
      "tray": {
        "icon-size": 18,
        "spacing": 8
      },
      "pulseaudio": {
        "format": "\uf028 {volume}%",
        "format-muted": "\uf026",
        "on-click": "pavucontrol"
      },
      "network": {
        "format-wifi": "\uf1eb {essid}",
        "format-ethernet": "\uf233 {ifname}",
        "format-disconnected": "\uf071",
        "tooltip-format": "{ifname}: {ipaddr}/{cidr}\n{essid}\n{bandwidthUpBits} up, {bandwidthDownBits} down"
      },
      "bluetooth": {
        "format": "\uf294",
        "format-disabled": "\uf294",
        "tooltip": true
      },
      "battery": {
        "format": "\uf241 {capacity}%",
        "format-charging": "\uf0e7 {capacity}%",
        "states": {
          "warning": 30,
          "critical": 15
        },
        "tooltip-format": "{timeTo} {power} W"
      },
      "custom/power": {
        "format": "\uf011",
        "tooltip": false,
        "on-click": "${powerMenu}"
      }
    }
  '';

  xdg.configFile."waybar/style.css".text = ''
    * {
      font-family: "Noto Sans";
      font-size: 11px;
      min-height: 0;
    }

    window#waybar {
      background: rgba(27, 30, 32, 0.96);
      color: #eff0f1;
      border-top: 1px solid #31363b;
    }

    #workspaces button {
      padding: 0 8px;
      color: #7f8c8d;
      background: transparent;
      border: none;
      border-bottom: 2px solid transparent;
    }

    #workspaces button.focused,
    #workspaces button.active {
      color: #eff0f1;
      border-bottom-color: #3daee9;
    }

    #workspaces button:hover {
      background: rgba(61, 174, 233, 0.15);
      color: #eff0f1;
    }

    #window {
      color: #bdc3c7;
      padding: 0 8px;
    }

    #clock,
    #tray,
    #pulseaudio,
    #network,
    #bluetooth,
    #battery,
    #custom-power,
    #language {
      padding: 0 9px;
    }

    #pulseaudio,
    #network,
    #bluetooth,
    #battery,
    #custom-power {
      font-family: "JetBrainsMono Nerd Font";
    }

    #battery.warning {
      color: #f67400;
    }

    #battery.critical {
      color: #da4453;
    }

    #custom-power:hover {
      color: #da4453;
    }

    tooltip {
      background: #1b1e20;
      border: 1px solid #3daee9;
    }
  '';

  xdg.configFile."fuzzel/fuzzel.ini".text = ''
    [main]
    font=Noto Sans:size=11
    dpi-aware=yes
    prompt=Запуск: 
    icons-enabled=yes
    icon-theme=breeze-dark
    terminal=kitty
    lines=12
    width=40

    [colors]
    background=1b1e20f2
    text=eff0f1ff
    match=3daee9ff
    selection=3daee9ff
    selection-text=1b1e20ff
    selection-match=eff0f1ff
    border=3daee9ff
  '';

  xdg.configFile."mako/config".text = ''
    max-visible=3
    width=380
    height=140
    margin=12
    padding=12
    anchor=top-right
    default-timeout=5000
    font=Noto Sans 10
    background-color=#1b1e20f2
    text-color=#eff0f1
    border-color=#3daee9
    border-size=2
    border-radius=6
    progress-color=over #3daee9ff
    icons=1
    icon-path=${pkgs.kdePackages.breeze-icons}/share/icons/breeze-dark:${pkgs.kdePackages.breeze-icons}/share/icons/hicolor
  '';

  xdg.configFile."hypr/hyprlock.conf".text = ''
    $font = Noto Sans

    general {
        hide_cursor = true
    }

    animations {
        enabled = true
        bezier = linear, 1, 1, 0, 0
        animation = fadeIn, 1, 5, linear
        animation = fadeOut, 1, 5, linear
        animation = inputFieldDots, 1, 2, linear
    }

    background {
        monitor =
        path = ${wallpaper}
        blur_passes = 3
    }

    input-field {
        monitor =
        size = 300, 50
        outline_thickness = 2
        inner_color = rgba(27, 30, 32, 0.65)
        outer_color = rgb(61, 174, 233)
        check_color = rgb(39, 174, 96)
        fail_color = rgb(218, 68, 83)
        font_color = rgb(239, 240, 241)
        font_family = $font
        fade_on_empty = false
        rounding = 6
        dots_spacing = 0.3
        placeholder_text = Пароль
        fail_text = $PAMFAIL
        position = 0, -120
        halign = center
        valign = center
    }

    label {
        monitor =
        text = $TIME
        font_size = 72
        font_family = $font
        color = rgb(239, 240, 241)
        position = 0, 160
        halign = center
        valign = center
    }

    label {
        monitor =
        text = cmd[update:60000] date +"%A, %d %B %Y"
        font_size = 20
        font_family = $font
        color = rgb(189, 195, 199)
        position = 0, 90
        halign = center
        valign = center
    }
  '';

  # Niri создаёт только последний компонент screenshot-path; родителя
  # ~/Pictures у нового профиля может не быть.
  home.activation.createNiriDirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/Pictures/Screenshots"
  '';

  # После rebuild конфиг waybar/mako меняется в store, а живой процесс
  # держит старую копию. SIGUSR2 и makoctl перечитывают файлы без logout.
  home.activation.reloadNiriShell = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${pkgs.procps}/bin/pkill -USR2 -x waybar 2>/dev/null || true
    ${pkgs.mako}/bin/makoctl reload 2>/dev/null || true
  '';
}
