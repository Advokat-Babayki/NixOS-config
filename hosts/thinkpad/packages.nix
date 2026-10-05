# ЗОНА ЧЕЛОВЕКА №1: пакеты уровня системы. Этот файл правится руками,
# всё остальное в репозитории — агентами. Личные пакеты — в
# modules/home/packages.nix.
#
# Правила именования, проверенные против nixpkgs 26.05:
#   - KDE-приложения лежат в pkgs.kdePackages.*, а не в pkgs.*.
#     Прежний список содержал 46 невалидных имён вроде pkgs.kate.
#   - Часть имён была переименована: btrfs->btrfs-progs, moby->docker,
#     telegram->telegram-desktop, xdg->xdg-utils, util->util-linux,
#     android->android-tools, claude->claude-code, umu->umu-launcher,
#     kexec->kexec-tools, wlr->wlr-randr, bcache->bcache-tools.
#   - pkgs.attr, pkgs.xorg, pkgs.nixos — атрибуты верхнего уровня, не пакеты.
#
# opencode берётся из nixpkgs-unstable: стабильная ветка отдаёт 1.15.10,
# unstable — 1.18.31. Всё остальное — из стабильной 26.05.

{
  pkgs,
  lib,
  ...
}:

let
  kde = pkgs.kdePackages;
in
{
  environment.systemPackages =
    with pkgs;
    [
      # --- Оболочки и редакторы ---
      # fish, git, kitty, alacritty дают programs.fish (системный и HM)
      # и HM-модули git/kitty/alacritty (тот же outPath) — явные копии
      # убраны. Терминалы без своих HM-модулей остались ниже.
      neovim
      micro
      vim
      nano
      tmux
      yazi

      # --- Терминалы ---
      kde.konsole

      # --- Системные утилиты ---
      btop
      htop
      duf
      fastfetch
      glances
      zoxide
      fzf
      bat
      fd
      ripgrep
      ripgrep-all
      tree
      ncurses
      which
      file
      man
      less
      gawk
      gh
      git-lfs
      lazygit
      jq
      yq

      # --- Администрирование и диски ---
      smartmontools
      hwinfo
      efibootmgr
      dosfstools
      exfatprogs
      btrfs-progs
      cryptsetup
      powertop
      stress-ng

      # --- Сеть ---
      iproute2
      iputils
      # bind (named) убран: services.bind выключен, для диагностики
      # хватает dnsutils (dig/host).
      dnsutils
      mtr
      nmap
      tcpdump
      netcat
      # tailscale и openssh дают services.tailscale/services.openssh
      # (тот же outPath) — явные копии убраны.
      iperf3

      # --- Сеть: утилиты для диагностики ---
      socat
      nload

      # --- Разработка ---
      cmake
      meson
      gcc
      go
      nodejs
      python3
      jdk
      rustup
      shellcheck
      statix
      deadnix
      # nixfmt (бывший nixfmt-rfc-style): в 26.05 имена объединены,
      # старый атрибут даёт предупреждение при сборке.
      nixfmt

      # --- Nix ---
      nix-output-monitor
      nix-update
      nvd
      cachix

      # --- Браузеры и коммуникации ---
      firefox
      chromium
      # Приватный браузер и Discord-клиент Vesktop. Оба есть в стабильной
      # ветке 26.05, нестабильная не нужна.
      librewolf
      vesktop
      telegram-desktop
      obsidian
      keepassxc

      # --- Мультимедиа ---
      vlc
      mpv
      haruna
      krita
      kde.gwenview
      kde.spectacle
      pavucontrol
      playerctl

      # --- Офис ---
      libreoffice-fresh

      # --- Файлы и диски (KDE) ---
      kde.dolphin
      kde.ark
      kde.filelight
      kde.partitionmanager
      kde.kate
      kde.kcalc

      # --- KDE: настройка системы ---
      kde.systemsettings
      kde.kwin
      kde.kinfocenter
      kde.khelpcenter
      kde.kwalletmanager
      kde.kwallet

      # --- KDE: интеграции ---
      kde.bluedevil
      kde.xdg-desktop-portal-kde
      kde.powerdevil
      kde.okular
      kde.krdp

      # --- Мобильные устройства ---
      jmtpfs
      android-tools
      scrcpy
      obexftp

      # --- Печать и сканирование ---
      # printscan в 26.05 отсутствует; сканирование подключается через
      # services.printing и пакет simple-scan при необходимости.
      cups
      hplip

      # --- Дисплей и ввод ---
      brightnessctl
      wlr-randr
      input-remapper

      # --- Игры ---
      # playerctl для медиаклавиш ThinkPad: он уже в разделе «Мультимедиа».
      # Minecraft намеренно не закреплён: сборки ставятся императивно через
      # Prism Launcher, версии свои.
      lutris
      prismlauncher
      # steam ставит programs.steam из modules/gaming.nix: явный пакет
      # убран, остался модульный (другой дрив той же версии).
      mangohud
      goverlay
      gamescope
      wine
      winetricks
      protontricks
      umu-launcher

      # --- Электроника и хобби ---
      arduino-ide
      esptool
      mosquitto
      bastet
      gtypist
      powershell

      # --- Прочее ---
      # tuned здесь НЕ перечислен: его и так добавляет services.tuned
      # (hosts/thinkpad/tuned.nix), вместе с tuned-adm и tuned-ppd в PATH.
      # earlyoom и docker дают services.earlyoom/virtualisation.docker
      # (тот же outPath) — явные копии убраны.
      syncthing
      flatpak
      fwupd
      _7zz
      unrar
      unzip
      rsync
    ];
}
