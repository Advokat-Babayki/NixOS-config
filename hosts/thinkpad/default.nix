# ThinkPad: точка входа. Собирает хост из модулей.
#
#   default.nix   — ядро хоста: imports, hostname, локаль, ядро, Nix
#   hardware.nix  — диски, LUKS, btrfs, своп, загрузчик
#   packages.nix  — environment.systemPackages
#   services.nix  — фоновые службы
#   ../../modules/ — переиспользуемые модули (desktop, audio, gaming, home, proxy)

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
    ../../modules/memory.nix
    ../../modules/networking.nix
    ../../modules/proxy.nix
    ../../modules/security.nix
    ../../modules/gaming.nix
    ../../modules/fonts.nix
    ../../modules/home
  ];

  # ---- Идентификация хоста ----
  networking.hostName = "AdvokatThinkPad";

  # ZFS требует hostId (модуль падает с assertion "ZFS requires networking.hostId
  # to be set"). Встроенный дефолт из profiles/base.nix до этой конфигурации не
  # доходит, поэтому значение нужно задать явно.
  #
  # ГРАБЛИ: hostid записывается в метку пула ZFS при его создании. Пул zpcachyos
  # создан установщиком CachyOS на ЭТОМ ЖЕ ноутбуке, поэтому значение обязано
  # совпасть с тем, что было тогда, — иначе zpool import откажет:
  #   "the pool has a hostid which does not match the system hostid".
  # Берём первые 8 символов /etc/machine-id (так генерирует установщик NixOS):
  #   ed6a6bb17ab5458a831ce05533751ce4 → ed6a6bb1
  networking.hostId = "ed6a6bb1";

  # По умолчанию NixOS импортирует при загрузке ЛЮБОЙ найденный zfs-пул
  # (forceImportRoot = true). С 26.11 дефолт станет false, и нам это нужно
  # сейчас: старый пул CachyOS не должен подхватываться сам при загрузке.
  # Импортируем только вручную и только read-only.
  boot.zfs.forceImportRoot = false;
  boot.zfs.forceImportAll = false;

  # ---- Платформа ----
  nixpkgs.hostPlatform = "x86_64-linux";

  # ---- Ядро: берётся из nixos-unstable ----
  # По умолчанию 26.05 даёт 6.18.54 (LTS). Ты выбрал более свежее ядро,
  # поэтому подключаем linuxPackages_latest из нестабильной ветки:
  # сейчас это 7.2.8 (установленная система работает на 7.2.7).
  #
  # Важно: ядро НЕЛЬЗя задавать через environment.systemPackages —
  # NixOS берёт его только отсюда, вместе с модулями и initrd.
  # Указание на nixos-unstable безопасно: ядро собирает весь свой
  # набор зависимостей сам, пользовательское окружение остаётся 26.05.
  boot.kernelPackages = unstablePkgs.linuxPackages_latest;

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

  # auto-optimise-store: в CachyOS (как и в Arch) дефолт — true, то есть
  # Nix хардлинкает одинаковые файлы в /nix/store. У одного и того же
  # пакета повторяются LICENSE, man-страницы, .so без изменений —
  # после хардлинков они занимают место ОДИН раз. На 7.5 ГБ RAM это даёт
  # заметно больше эффективного кэша страниц.
  # Цена — трата CPU при записи в store, для ноутбука незаметно.
  nix.settings.auto-optimise-store = true;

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
