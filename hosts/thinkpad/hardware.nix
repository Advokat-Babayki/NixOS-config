# Аппаратная конфигурация ThinkPad (Ryzen 7 3700U / Radeon Vega Mobile).
# Основа — рабочий /etc/fstab, созданный установщиком NixOS 26.05.
#
# Раскладка дисков (lsblk):
#   sda1  vfat        1G    /boot          UUID 35DD-6A9C
#   sda2  crypto_LUKS 921G  -> btrfs        UUID 2043fc2a-bcd1-4e68-91e7-91dafdd8c823
#         └─ btrfs subvolumes: 5 = "/", 256 = "home", 257 = "nix"
#   sda3  crypto_LUKS 8.8G  НЕ ИСПОЛЬЗУЕТСЯ (создан установщиком, не задействован).
#                      Своп — это файл /swapfile внутри расшифрованного корня.
#
# ВАЖНО: 2043fc2a-… — это UUID LUKS-контейнера, а не btrfs. Внутренний UUID btrfs
# (4d68dbbd-ff31-49e1-8b39-24ab706e7eda) в конфигурации не используется: путь идёт
# через /dev/mapper/luks-2043fc2a-…, который создаёт cryptsetup в initrd.
#
# Второй LUKS-контейнер (sda3) намеренно НЕ включён в boot.initrd.luks.devices,
# чтобы при загрузке запрашивался ровно ОДИН пароль — как сейчас.
#
# ГРАБЛИ (проверено на ядре 7.2.7, покой 2026-09-29): для "/" нельзя писать
# options = [ "subvol=" ]. Пустое значение ядро отвергает, initrd не стартует.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- Загрузчик: systemd-boot (уже установлен, Secure Boot выключен) ----
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # Хранить до 10 поколений, чтобы был откат через меню загрузчика.
  boot.loader.systemd-boot.configurationLimit = 10;

  # ---- LUKS: ровно один контейнер, один пароль при загрузке ----
  boot.initrd.luks.devices."luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823".device =
    "/dev/disk/by-uuid/2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
  # sda3 не расшифровывается: пароль не спрашивается, раздел не монтируется.
  boot.initrd.kernelModules = [ "btrfs" "dm_crypt" ];
  # Ставим root=/ на маппер, а не на UUID контейнера.
  boot.kernelParams = [ "rd.luks.uuid=2043fc2a-bcd1-4e68-91e7-91dafdd8c823" ];

  # ---- Файловые системы (1:1 с рабочим /etc/fstab) ----
  #
  # ВАЖНО: у "/" НЕТ опции subvol. Ядро отвергает пустое значение с ошибкой
  #   fsconfig() failed: btrfs: Bad value for 'subvol'
  # и initrd падает с "Failed to mount /sysroot" → emergency shell.
  # Без опций btrfs монтирует default-субволюм, а он здесь subvolid 5
  # (верхний) — ровно то, что нужно. Именно так выглядит рабочий fstab.
  fileSystems."/" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
  };

  fileSystems."/home" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [ "subvol=home" ];
  };

  # x-initrd.mount NixOS подставляет для /nix сам — в options его указывать
  # не нужно, иначе в fstab он дублируется.
  fileSystems."/nix" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [ "subvol=nix" ];
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/35DD-6A9C";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  # ---- Своп: файл 8 ГБ внутри зашифрованного корня ----
  # Файл уже создан установщиком (8589934592 байт) и помечен NOCOW, что
  # обязательно для btrfs. Пересоздавать не нужно — просто подключаем.
  # Опция называется randomEncryption (не randomTruncate): перед каждым
  # включением свободные страницы файла заполняются случайными байтами,
  # чтобы в своп не утекало содержимое памяти.
  swapDevices = [
    {
      device = "/swapfile";
      randomEncryption = true;
    }
  ];

  # ---- Диски ----
  # Диск CachyOS (nvme0n1p2, zfs, 949 ГБ): поддержка ZFS включена, но пул
  # импортируется ВРУЧНУЮ — автоимпорта нет:
  #   sudo zpool import -R /mnt/oldhome -o readonly=on zpcachyos   # смонтировать
  #   sudo zpool export zpcachyos                                # размонтировать
  # readonly=on обязателен: пул старый, запись в него не нужна.
  #
  # В nixpkgs 26.05 достаточно "zfs" в boot.supportedFilesystems. Модуль
  # zfs.nix сам выставляет boot.zfs.enabled (опция readOnly, задавать нельзя
  # — будет ошибка "read-only, set multiple times") и сам подбирает
  # boot.zfs.modulePackage под текущее ядро. Старое zfsPackages больше нет.
  # Проверено: modulePackage = zfs 2.4.4, ядро = linux-7.2.8 — версии совпадают.
  boot.supportedFilesystems = [ "btrfs" "vfat" "ext4" "exfat" "ntfs" "fuseblk" "zfs" ];
}
