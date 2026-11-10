# Системные пакеты. Программы с настройками живут в modules/apps/ и
# modules/home/ — здесь только мелкие утилиты без настроек.
#
# Правила именования, проверенные против nixpkgs 26.05:
#   - KDE-приложения лежат в pkgs.kdePackages.*, а не в pkgs.*.
#     Прежний список содержал 46 невалидных имён вроде pkgs.kate.
#   - Часть имён была переименована: btrfs->btrfs-progs, moby->docker,
#     telegram->telegram-desktop, xdg->xdg-utils, util->util-linux,
#     android->android-tools, claude->claude-code, umu->umu-launcher,
#     kexec->kexec-tools, wlr->wlr-randr, bcache->bcache-tools.
#   - pkgs.attr, pkgs.xorg, pkgs.nixos — атрибуты верхнего уровня, не пакеты.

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
      # fish, git, kitty, alacritty, vim дают programs.fish (системный и HM)
      # и HM-модули git/kitty/alacritty/vim — явные копии
      # убраны. Терминалы без своих HM-модулей остались ниже.
      neovim
      micro
      tmux
      yazi
      ffmpeg
      kid3
      exiftool

      # --- Терминалы ---
      # konsole, как и KDE-пакеты ниже, ставит services.desktopManager.plasma6
      # (тот же outPath) — явные копии убраны. Без своего модуля остались
      # только filelight, partitionmanager, kcalc.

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
      file
      gh
      git-lfs
      lazygit
      jq
      yq
      usbutils
      # --- Администрирование и диски ---
      smartmontools
      hwinfo
      efibootmgr
      powertop
      stress-ng

      # --- Сеть ---
      # bind (named) убран: services.bind выключен, для диагностики
      # хватает dnsutils (dig/host).
      dnsutils
      mtr
      nmap
      tcpdump
      # hashcat: перебор WPA-хешей (mode 22000), GPU через ROCm OpenCL
      # из modules/hardware/amd.nix.
      hashcat
      # hcxtools: hcxpcapngtool конвертирует .pcap в .hc22000.
      hcxtools
      # tailscale даёт services.tailscale, openssh-клиент — programs.ssh
      # через corePackages (сервер выключен): явные копии убраны.
      iperf3

      # --- Сеть: утилиты для диагностики ---
      socat
      nload
      qbittorrent

      # --- Разработка ---
      cmake
      meson
      gcc
      # make/gnumake: без него не собирается большинство C-проектов
      # (autotools, Makefile). В PATH не было ни make, ни gmake.
      gnumake
      # gdb: отладчик под gcc. clang-tools даёт clangd/clang-format/
      # clang-tidy для LSP в zed и nvim, отдельный clang не нужен.
      gdb
      clang-tools
      # valgrind: поиск утечек и ошибок памяти; cppcheck — статический
      # анализ; bear — генерация compile_commands.json для clangd.
      valgrind
      cppcheck
      bear
      go
      nodejs
      codex
      (python3.withPackages (ps: with ps; [ mutagen ]))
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
      pavucontrol
      playerctl

      # --- Офис ---
      libreoffice-fresh

      # --- Файлы и диски (KDE) ---
      kde.filelight
      kde.partitionmanager
      kde.kcalc

      # --- KDE: настройка системы и интеграции — всё из plasma6-модуля ---

      # --- Мобильные устройства ---
      jmtpfs
      android-tools
      scrcpy

      # --- Печать и сканирование ---
      # Принтера нет: cups/hplip удалены, services.printing выключена.

      # --- Дисплей и ввод ---
      # input-remapper не нужен, служба не включается.
      brightnessctl
      wlr-randr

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
      # arduino-cli: сборка и прошивка скетчей ESP32 без GUI (arduino-ide
      # в 26.05 ставит только Electron-обёртку, CLI внутри нет).
      arduino-cli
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
      # syncthing — в modules/apps/syncthing.nix вместе с юнитом.
      # fwupd даёт services.fwupd (включает plasma6-модуль, тот же
      # outPath) — явная копия убрана.
      _7zz
      unrar
      unzip
      # trash-cli: команда tresh в fish (modules/apps/fish.nix) кладёт
      # файлы в корзину freedesktop, её же показывает Dolphin.
      trash-cli
    ];
}
