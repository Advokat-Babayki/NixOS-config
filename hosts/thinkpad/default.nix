# ThinkPad: точка входа. Собирает хост из модулей.
#
#   default.nix   — ядро хоста: imports, hostname, локаль, ядро, Nix
#   hardware.nix  — диски, LUKS, btrfs, своп, загрузчик
#   packages.nix  — environment.systemPackages
#   services.nix  — фоновые службы
#   ../../modules/ — переиспользуемые модули (desktop, audio, gaming, home)

{
  lib,
  config,
  pkgs,
  unstablePkgs,
  ...
}:

{
  imports = [
    ./hardware.nix
    ./packages.nix
    ./services.nix
    ../../modules/desktop
    ../../modules/hardware
    ../../modules/audio.nix
    ../../modules/networking.nix
    ../../modules/security.nix
    ../../modules/gaming.nix
    ../../modules/fonts.nix
    ../../modules/home
  ];

  # ---- Идентификация хоста ----
  networking.hostName = "AdvokatThinkPad";

  # ---- Ядро: 7.2.7 по умолчанию на 26.05, без ручного newest-kernel ----
  # Раньше конфиг ставил pkgs.linuxPackages_latest — это уводит систему
  # с проверенного ядра релиза на непротестированное. Оставляем стабильное.
  nixpkgs.hostPlatform = "x86_64-linux";

  # ---- Локаль, часовой пояс, клавиатура ----
  time.timeZone = "Europe/Saratov";
  i18n.defaultLocale = "ru_RU.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "ru_RU.UTF-8";
    LC_COLLATE = "ru_RU.UTF-8";
    LC_CTYPE = "ru_RU.UTF-8";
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

  # ---- Nix: flakes ----
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nixpkgs.config.allowUnfree = true;

  # ---- Файловые системы: tmpfs для /tmp ----
  boot.tmp.useTmpfs = true;

  # ---- Права и маски ----
  # umask 0022 для совместимости с Windows-разделами, которые монтируются позже.
  # Домашние каталоги остаются 0700 (см. users.nix в modules/home).

  # ---- Электропитание: не выключать дисплей на батарее агрессивно ----
  services.upower.enable = true;

  # ---- Версия состояния ----
  # Фиксирует формат конфигов. Менять только при осознанной миграции.
  system.stateVersion = "26.05";
}
