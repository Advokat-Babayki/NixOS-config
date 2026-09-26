# MONOLITHIC NixOS configuration for ThinkPad.
# Migrated from CachyOS (KDE Plasma 6 Wayland, fish, AMD Ryzen 7 3700U / Radeon Vega Mobile).
# Audit snapshot: 625 explicit pacman packages, 38 AUR packages, see audit/.
#
# Mapping notes (pacman -> nixpkgs):
# - CachyOS-specific packages EXCLUDED (not applicable on NixOS):
#   cachyos-*, linux-cachyos*, limine, mkinitcpio, pacman-contrib, paru, octopi,
#   reflector, chwd, hwdetect, cachyos-rate-mirrors, cachyos-kernel-manager.
# - lib32-* mass (~70 pkgs, Steam/Wine runtime) REPLACED by:
#   hardware.graphics.enable32Bit + programs.steam.enable + programs.gamemode.
# - plasma-*, kde-*, sddm, pipewire-*, wireplumber come via Plasma 6 / PipeWire modules below.
# - AUR without nixpkgs equivalent (install manually via flatpak/AppImage, see README):
#   deepseek-harness-bin, hytale-launcher-bin, koala-clash, throne-bin,
#   pacextractor-git, arduino-ide-bin (use nixpkgs arduino-ide instead).
# - minecraft-launcher -> prismlauncher. powershell-lts-bin -> powershell.
#   gtypist-git -> gtypist. jmtpfs -> jmtpfs. ventoy-bin -> ventoy.
# - Services mapping: NetworkManager, bluetooth, docker, tailscale, openssh,
#   avahi, earlyoom, tuned, firewall (replaces ufw), fstrim, ananicy.
#   NOT ported (no NixOS module / not needed): zapret, grdcontrol,
#   cachyos-iw-set-regdomain, arch-update.timer (use `nix flake update`),
#   psd.service (profile-sync-daemon, optional).
# - Private data is NEVER stored here: no SSH keys, GPG, KeePass DBs, tokens,
#   passwords, browser cookies, shell history. fish function proxy.fish
#   (references KeePass path) intentionally NOT ported.

{ config, pkgs, lib, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  # ---- Nix itself ----
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;

  # ---- Boot (systemd-boot on the new SSD, CachyOS disk untouched) ----
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # ZFS support kept so the old CachyOS pool (zpcachyos) can be imported
  # MANUALLY for data copy. Nothing is auto-imported.
  boot.supportedFilesystems = [ "ext4" "btrfs" "xfs" "ntfs" "vfat" "zfs" ];
  # ---- Kernel: latest, as chosen by the installer ----
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # ---- X11 + keyboard layout + printing (as in installer-generated config) ----
  # Plasma session itself stays Wayland; X11 is kept for XWayland compatibility.
  services.xserver.enable = true;
  services.xserver.xkb = {
    layout = "us,ru";
    options = "grp:caps_toggle";
    variant = "";
  };
  services.printing.enable = true;

  # ---- Host, locale, time ----
  networking.hostName = "AdvokatThinkPad"; # flake-цель при этом .#thinkpad
  networking.networkmanager.enable = true;
  networking.firewall.enable = true; # replaces ufw

  time.timeZone = "Europe/Saratov";
  i18n.defaultLocale = "ru_RU.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "ru_RU.UTF-8";
    LC_IDENTIFICATION = "ru_RU.UTF-8";
    LC_MEASUREMENT = "ru_RU.UTF-8";
    LC_MONETARY = "ru_RU.UTF-8";
    LC_NAME = "ru_RU.UTF-8";
    LC_NUMERIC = "ru_RU.UTF-8";
    LC_PAPER = "ru_RU.UTF-8";
    LC_TELEPHONE = "ru_RU.UTF-8";
    LC_TIME = "ru_RU.UTF-8";
  };
  console.keyMap = "us";

  # ---- Display: KDE Plasma 6 on Wayland + SDDM ----
  services.displayManager.sddm.enable = true;
  services.displayManager.sddm.wayland.enable = true;
  services.desktopManager.plasma6.enable = true;

  # ---- Graphics: AMD Ryzen 7 3700U / Radeon Vega Mobile ----
  hardware.graphics.enable = true;
  hardware.graphics.enable32Bit = true; # replaces lib32-* mass
  hardware.amdgpu.initrd.enable = true;
  hardware.cpu.amd.updateMicrocode = true;
  hardware.enableRedistributableFirmware = true;

  # ---- Audio: PipeWire (replaces pipewire-alsa/pulse, wireplumber user units) ----
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };

  # ---- Bluetooth, printing-adjacent, discovery ----
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  # ---- Services (from enabled systemctl units) ----
  services.openssh.enable = true;
  services.tailscale.enable = true;
  services.earlyoom.enable = true;
  services.tuned.enable = true; # tuned + tuned-ppd; power-profiles-daemon left disabled (conflicts)
  services.fstrim.enable = true;
  services.ananicy.enable = true; # was ananicy-cpp.service
  virtualisation.docker.enable = true; # covers docker + containerd

  # ---- User ----
  users.users.advokat_babayki = {
    isNormalUser = true;
    uid = 1000;
    description = "advokat_babayki";
    extraGroups = [ "wheel" "networkmanager" "video" "audio" "storage" "docker" "adbusers" ];
    shell = pkgs.fish;
  };
  programs.fish.enable = true;

  # ---- Gaming (replaces cachyos-gaming-*, proton-cachyos-*, lib32-*) ----
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
  };
  programs.gamemode.enable = true;

  programs.git.enable = true;
  programs.neovim.enable = true;

  # ---- Fonts (replaces ttf-*, noto-*, awesome-terminal-fonts) ----
  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    nerd-fonts.jetbrains-mono
  ];

  # ---- System software (curated from pacman -Qqe, nixpkgs names) ----
  environment.systemPackages = with pkgs; [
    # shells / terminals / editors
    fish
    alacritty
    kitty
    neovim
    micro
    vim
    nano
    tmux
    yazi

    # dev
    git
    gh
    cmake
    meson
    go
    rustup
    nodejs
    python3
    jdk
    claude-code
    opencode

    # desktop KDE / utils
    kdePackages.ark
    kdePackages.dolphin
    kdePackages.kate
    kdePackages.kcalc
    kdePackages.kdeconnect-kde
    kdePackages.konsole
    kdePackages.kscreen
    kdePackages.kwalletmanager
    kdePackages.gwenview
    haruna
    krita
    kdePackages.spectacle
    kdePackages.filelight
    kdePackages.partitionmanager
    kdePackages.kdialog
    kdePackages.plasma-systemmonitor
    kdePackages.kdeconnect-kde
    pavucontrol
    keepassxc

    # browsers / comms
    firefox
    chromium
    telegram-desktop

    # media / docs
    vlc
    mpv
    libreoffice-fresh
    obsidian
    qbittorrent

    # tiling / wayland extras (niri session available alongside Plasma)
    niri
    fuzzel
    swaylock
    waybar
    brightnessctl
    wlr-randr
    playerctl

    # system / admin
    _7zz
    unrar
    unzip
    ripgrep
    tree
    rsync
    btop
    duf
    fastfetch
    glances
    hwinfo
    smartmontools
    efibootmgr
    dosfstools
    exfatprogs
    btrfs-progs
    cryptsetup
    android-tools
    scrcpy
    tailscale
    openssh
    syncthing
    flatpak
    fwupd
    iperf3
    jmtpfs
    esptool
    mosquitto

    # gaming / wine
    lutris
    prismlauncher # replaces minecraft-launcher
    mangohud
    goverlay
    gamescope
    wine
    winetricks
    protontricks
    umu-launcher

    # from AUR with nixpkgs equivalents
    bastet
    gtypist
    arduino-ide # replaces arduino-ide-bin
    powershell # replaces powershell-lts-bin
    ventoy # replaces ventoy-bin

    # monitoring / tuning
    earlyoom
    tuned
  ];

  # ---- Home Manager (dotfiles + git identity, single monolithic block) ----
  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.backupFileExtension = "hm-backup";
  home-manager.users.advokat_babayki = { pkgs, ... }: {
    home.username = "advokat_babayki";
    home.homeDirectory = "/home/advokat_babayki";
    home.stateVersion = "26.05";

    programs.git = {
      enable = true;
      userName = "Advokat-Babayki";
      userEmail = "hdp58804@gmail.com";
    };

    # fish prompt + tailscale aliases (ported from ~/.config/fish/config.fish)
    home.file.".config/fish/config.fish".text = ''
      fastfetch
      if status is-interactive
          # Убираем стандартное приветствие
          set -g fish_greeting ""

          # Функция для отрисовки промпта
          function fish_prompt
              set -l last_status $status
              set -l cyan (set_color 03edf9)
              set -l pink (set_color ff7edb)
              set -l yellow (set_color fede5d)
              set -l green (set_color 72f1b8)
              set -l red (set_color fe4450)
              set -l normal (set_color normal)

              # Символы Nerd Font
              set -l folder_icon " "
              set -l git_icon "󰊢 "
              set -l lambda_icon "󰘧 "

              echo ""

              # Первая строка: Иконка папки + Путь
              echo -n -s $pink "┌── " $yellow $folder_icon $cyan (prompt_pwd) $normal

              # Индикация Git
              set -l git_info (fish_vcs_prompt)
              if test -n "$git_info"
                  echo -n -s $pink " ─ " $green $git_icon $git_info $normal
              end

              echo ""

              # Вторая строка: Уголок и лямбда
              if test $last_status -eq 0
                  echo -n -s $pink "└─" $yellow "$lambda_icon " $normal
              else
                  echo -n -s $pink "└─" $red "󰅙 " $normal
              end
          end

          # Цвета синтаксиса в самом Fish
          set -g fish_color_command 03edf9 --bold
          set -g fish_color_param 9dffff
          set -g fish_color_quote fede5d
          set -g fish_color_error fe4450
      end

      # Включить Tailscale и поднять соединение
      alias ts-on="sudo systemctl start tailscaled && sudo tailscale up"

      # Разорвать соединение и полностью остановить сервис
      alias ts-off="sudo tailscale down && sudo systemctl stop tailscaled"

      # Быстрый чек статуса
      alias ts-st="tailscale status"
    '';

    # music.fish ported; proxy.fish SKIPPED (references KeePass file)
    home.file.".config/fish/functions/music.fish".text = ''
      function music --description 'alias music=mpv --no-video --volume=50 --shuffle --loop-playlist ./NAS/Music'
          mpv --no-video --volume=50 --shuffle --loop-playlist ./NAS/Music $argv
      end
    '';

    # kitty (ported from ~/.config/kitty/kitty.conf)
    home.file.".config/kitty/kitty.conf".text = ''
      # --- Шрифты ---
      font_family      JetBrainsMono Nerd Font
      bold_font        JetBrainsMono Nerd Font Bold
      italic_font      JetBrainsMono Nerd Font Italic
      font_size        11.0

      # --- Цвета (Retro Cyberpunk) ---
      background            #241b2f
      foreground            #ffffff
      cursor                #ff7edb
      selection_background  #493f5e
      color0                #241b2f
      color8                #493f5e
      color1                #fe4450
      color9                #ff7e79
      color2                #72f1b8
      color10               #adf7d1
      color3                #fede5d
      color11               #fef9a2
      color4                #03edf9
      color12               #67f4f1
      color5                #ff7edb
      color13               #fe4450
      color6                #2fe2f9
      color14               #9dffff
      color7                #ffffff
      color15               #b3b1ad

      # --- Окно и Эстетика ---
      window_padding_width  15
      background_opacity    0.85
      background_blur       20
      hide_window_decorations no
      enable_audio_bell     no

      confirm_os_window_close 0
      cursor_trail 3
      paste_actions replace-dangerous-control-codes,confirm-if-large
    '';

    # alacritty (ported from ~/.config/alacritty/alacritty.toml)
    xdg.configFile."alacritty/alacritty.toml".text = ''
      # === НАСТРОЙКИ ОКНА ===
      [window]
      opacity = 0.5
      blur = true
      startup_mode = "Windowed"

      [window.padding]
      x = 12
      y = 12

      # === ШРИФТЫ ===
      [font]
      normal = { family = "JetBrainsMono Nerd Font", style = "Regular" }
      bold = { family = "JetBrainsMono Nerd Font", style = "Bold" }
      size = 10

      [font.offset]
      x = 0
      y = -2

      # === ЦВЕТОВАЯ СХЕМА (WhiteOnBlack) ===
      [colors.primary]
      background = "#000000"
      foreground = "#ffffff"

      [colors.normal]
      black =   "#1b1e20"
      red =     "#ff5454"
      green =   "#54ff54"
      yellow =  "#ffff54"
      blue =    "#5454ff"
      magenta = "#ff54ff"
      cyan =    "#54ffff"
      white =   "#ffffff"

      [colors.bright]
      black =   "#686868"
      red =     "#ff8484"
      green =   "#84ff84"
      yellow =  "#ffff84"
      blue =    "#8484ff"
      magenta = "#ff84ff"
      cyan =    "#84ffff"
      white =   "#ffffff"

      # === КУРСОР ===
      [cursor.style]
      shape = "Block"
      blinking = "Always"

      [cursor]
      blink_interval = 500

      # === ГОРЯЧИЕ КЛАВИШИ ===
      [[keyboard.bindings]]
      action = "Copy"
      key = "C"
      mods = "Control|Shift"

      [[keyboard.bindings]]
      action = "Paste"
      key = "V"
      mods = "Control|Shift"
    '';

    # niri (ported from ~/.config/niri/config.kdl, 623 lines, stock keybinds)
    xdg.configFile."niri/config.kdl".text = ''
      input {
          keyboard {
              xkb {
              }
              numlock
          }
          touchpad {
              tap
              natural-scroll
          }
          mouse {
          }
          trackpoint {
          }
      }
      /-output "eDP-1" {
          mode "1920x1080@120.030"
          scale 2
          transform "normal"
          position x=1280 y=0
      }
      layout {
          gaps 16
          center-focused-column "never"
          preset-column-widths {
              proportion 0.33333
              proportion 0.5
              proportion 0.66667
          }
          default-column-width { proportion 0.5; }
          focus-ring {
              width 4
              active-color "#7fc8ff"
              inactive-color "#505050"
          }
          border {
              off
              width 4
              active-color "#ffc87f"
              inactive-color "#505050"
              urgent-color "#9b0000"
          }
          shadow {
              softness 30
              spread 5
              offset x=0 y=5
              color "#0007"
          }
          struts {
          }
      }
      spawn-at-startup "waybar"
      hotkey-overlay {
      }
      screenshot-path "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"
      animations {
      }
      window-rule {
          match app-id=r#"^org\.wezfurlong\.wezterm$"#
          default-column-width {}
      }
      window-rule {
          match app-id=r#"firefox$"#
          title="^Picture-in-Picture$"
          open-floating true
      }
      /-window-rule {
          match app-id=r#"^org\.keepassxc\.KeePassXC$"#
          match app-id=r#"^org\.gnome\.World\.Secrets$"#
          block-out-from "screen-capture"
      }
      /-window-rule {
          geometry-corner-radius 12
          clip-to-geometry true
      }
      binds {
          Mod+Shift+Slash { show-hotkey-overlay; }
          Mod+T hotkey-overlay-title="Open a Terminal: alacritty" { spawn "alacritty"; }
          Mod+D hotkey-overlay-title="Run an Application: fuzzel" { spawn "fuzzel"; }
          Super+Alt+L hotkey-overlay-title="Lock the Screen: swaylock" { spawn "swaylock"; }
          Super+Alt+S allow-when-locked=true hotkey-overlay-title=null { spawn-sh "pkill orca || exec orca"; }
          XF86AudioRaiseVolume allow-when-locked=true { spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.0"; }
          XF86AudioLowerVolume allow-when-locked=true { spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1-"; }
          XF86AudioMute        allow-when-locked=true { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"; }
          XF86AudioMicMute     allow-when-locked=true { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"; }
          XF86AudioPlay        allow-when-locked=true { spawn-sh "playerctl play-pause"; }
          XF86AudioStop        allow-when-locked=true { spawn-sh "playerctl stop"; }
          XF86AudioPrev        allow-when-locked=true { spawn-sh "playerctl previous"; }
          XF86AudioNext        allow-when-locked=true { spawn-sh "playerctl next"; }
          XF86MonBrightnessUp allow-when-locked=true { spawn "brightnessctl" "--class=backlight" "set" "+10%"; }
          XF86MonBrightnessDown allow-when-locked=true { spawn "brightnessctl" "--class=backlight" "set" "10%-"; }
          Mod+O repeat=false { toggle-overview; }
          Mod+Q repeat=false { close-window; }
          Mod+Left  { focus-column-left; }
          Mod+Down  { focus-window-down; }
          Mod+Up    { focus-window-up; }
          Mod+Right { focus-column-right; }
          Mod+H     { focus-column-left; }
          Mod+J     { focus-window-down; }
          Mod+K     { focus-window-up; }
          Mod+L     { focus-column-right; }
          Mod+Ctrl+Left  { move-column-left; }
          Mod+Ctrl+Down  { move-window-down; }
          Mod+Ctrl+Up    { move-window-up; }
          Mod+Ctrl+Right { move-column-right; }
          Mod+Ctrl+H     { move-column-left; }
          Mod+Ctrl+J     { move-window-down; }
          Mod+Ctrl+K     { move-window-up; }
          Mod+Ctrl+L     { move-column-right; }
          Mod+Home { focus-column-first; }
          Mod+End  { focus-column-last; }
          Mod+Ctrl+Home { move-column-to-first; }
          Mod+Ctrl+End  { move-column-to-last; }
          Mod+Shift+Left  { focus-monitor-left; }
          Mod+Shift+Down  { focus-monitor-down; }
          Mod+Shift+Up    { focus-monitor-up; }
          Mod+Shift+Right { focus-monitor-right; }
          Mod+Shift+H     { focus-monitor-left; }
          Mod+Shift+J     { focus-monitor-down; }
          Mod+Shift+K     { focus-monitor-up; }
          Mod+Shift+L     { focus-monitor-right; }
          Mod+Shift+Ctrl+Left  { move-column-to-monitor-left; }
          Mod+Shift+Ctrl+Down  { move-column-to-monitor-down; }
          Mod+Shift+Ctrl+Up    { move-column-to-monitor-up; }
          Mod+Shift+Ctrl+Right { move-column-to-monitor-right; }
          Mod+Shift+Ctrl+H     { move-column-to-monitor-left; }
          Mod+Shift+Ctrl+J     { move-column-to-monitor-down; }
          Mod+Shift+Ctrl+K     { move-column-to-monitor-up; }
          Mod+Shift+Ctrl+L     { move-column-to-monitor-right; }
          Mod+Page_Down      { focus-workspace-down; }
          Mod+Page_Up        { focus-workspace-up; }
          Mod+U              { focus-workspace-down; }
          Mod+I              { focus-workspace-up; }
          Mod+Ctrl+Page_Down { move-column-to-workspace-down; }
          Mod+Ctrl+Page_Up   { move-column-to-workspace-up; }
          Mod+Ctrl+U         { move-column-to-workspace-down; }
          Mod+Ctrl+I         { move-column-to-workspace-up; }
          Mod+Shift+Page_Down { move-workspace-down; }
          Mod+Shift+Page_Up   { move-workspace-up; }
          Mod+Shift+U         { move-workspace-down; }
          Mod+Shift+I         { move-workspace-up; }
          Mod+WheelScrollDown      cooldown-ms=150 { focus-workspace-down; }
          Mod+WheelScrollUp        cooldown-ms=150 { focus-workspace-up; }
          Mod+Ctrl+WheelScrollDown cooldown-ms=150 { move-column-to-workspace-down; }
          Mod+Ctrl+WheelScrollUp   cooldown-ms=150 { move-column-to-workspace-up; }
          Mod+WheelScrollRight      { focus-column-right; }
          Mod+WheelScrollLeft       { focus-column-left; }
          Mod+Ctrl+WheelScrollRight { move-column-right; }
          Mod+Ctrl+WheelScrollLeft  { move-column-left; }
          Mod+Shift+WheelScrollDown      { focus-column-right; }
          Mod+Shift+WheelScrollUp        { focus-column-left; }
          Mod+Ctrl+Shift+WheelScrollDown { move-column-right; }
          Mod+Ctrl+Shift+WheelScrollUp   { move-column-left; }
          Mod+1 { focus-workspace 1; }
          Mod+2 { focus-workspace 2; }
          Mod+3 { focus-workspace 3; }
          Mod+4 { focus-workspace 4; }
          Mod+5 { focus-workspace 5; }
          Mod+6 { focus-workspace 6; }
          Mod+7 { focus-workspace 7; }
          Mod+8 { focus-workspace 8; }
          Mod+9 { focus-workspace 9; }
          Mod+Ctrl+1 { move-column-to-workspace 1; }
          Mod+Ctrl+2 { move-column-to-workspace 2; }
          Mod+Ctrl+3 { move-column-to-workspace 3; }
          Mod+Ctrl+4 { move-column-to-workspace 4; }
          Mod+Ctrl+5 { move-column-to-workspace 5; }
          Mod+Ctrl+6 { move-column-to-workspace 6; }
          Mod+Ctrl+7 { move-column-to-workspace 7; }
          Mod+Ctrl+8 { move-column-to-workspace 8; }
          Mod+Ctrl+9 { move-column-to-workspace 9; }
          Mod+BracketLeft  { consume-or-expel-window-left; }
          Mod+BracketRight { consume-or-expel-window-right; }
          Mod+Comma  { consume-window-into-column; }
          Mod+Period { expel-window-from-column; }
          Mod+R { switch-preset-column-width; }
          Mod+Shift+R { switch-preset-window-height; }
          Mod+Ctrl+R { reset-window-height; }
          Mod+F { maximize-column; }
          Mod+Shift+F { fullscreen-window; }
          Mod+Ctrl+F { expand-column-to-available-width; }
          Mod+C { center-column; }
          Mod+Ctrl+C { center-visible-columns; }
          Mod+Minus { set-column-width "-10%"; }
          Mod+Equal { set-column-width "+10%"; }
          Mod+Shift+Minus { set-window-height "-10%"; }
          Mod+Shift+Equal { set-window-height "+10%"; }
          Mod+V       { toggle-window-floating; }
          Mod+Shift+V { switch-focus-between-floating-and-tiling; }
          Mod+W { toggle-column-tabbed-display; }
          Print { screenshot; }
          Ctrl+Print { screenshot-screen; }
          Alt+Print { screenshot-window; }
          Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
          Mod+Shift+E { quit; }
          Ctrl+Alt+Delete { quit; }
          Mod+Shift+P { power-off-monitors; }
      }
    '';
  };

  system.stateVersion = "26.05"; # matches the installed 26.05 system, do not change
}
