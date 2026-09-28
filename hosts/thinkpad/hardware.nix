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
  fileSystems."/" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    # subvol= (пустое значение) = subvolid 5, верхний субволюм.
    options = [ "subvol=" ];
  };

  fileSystems."/home" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [ "subvol=home" ];
  };

  fileSystems."/nix" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [
      "subvol=nix"
      "x-initrd.mount"
    ];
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
  # Диск CachyOS (nvme0n1p2, zfs, 949 ГБ) намеренно не задействован:
  # данные уже перенесены, автоимпорт не выполняется.
  boot.supportedFilesystems = [ "btrfs" "vfat" "ext4" "exfat" "ntfs" "fuseblk" ];
}
