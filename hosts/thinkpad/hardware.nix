# Аппаратная конфигурация ThinkPad (Ryzen 7 3700U / Radeon Vega Mobile):
# загрузчик, LUKS, btrfs, своп, параметры ядра. Основа — рабочий /etc/fstab
# от установщика NixOS 26.05. Выбор самого ядра — в kernel.nix.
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
  #
  # amd_pstate=active здесь НЕ указываем — параметр бесполезен на этом CPU.
  # Проверено: после его добавления scaling_driver остался acpi-cpufreq,
  # /sys/module/amd_pstate не появился, в journal нет ни одного сообщения
  # от amd_pstate. Причина видна в drivers/cpufreq/amd-pstate.c:
  #   if ((boot_cpu_data.x86 == 0x17) && (boot_cpu_data.x86_model < 0x30))
  #           return -EOPNOTSUPP;      /* pr_debug_once, не печатается */
  # Здесь family 17h, model 0x18 (см. /proc/cpuinfo), то есть условие
  # выполняется и драйвер не грузится НИ В ОДНОМ режиме, включая passive.
  # Согласуется: во флагах CPU нет cppc, таблицы CPPC в
  # /sys/firmware/acpi/tables/ нет, а ACPI отдаёт bios_limit = 2300000
  # при cpuinfo_max_freq = 4000000 — то есть 2.3 ГГц это потолок
  # прошивки (_CPC), governor его не поднимает. Настоящие 3.9 ГГц на этом
  # ноуте доступны только если Lenovo добавит CPPC в BIOS.
  # Управление профилями при acpi-cpufreq делает tuned-ppd
  # (hosts/thinkpad/tuned.nix).
  #
  # mitigations=off — как в CachyOS. Без этого в /sys/.../vulnerabilities
  # видно "SMT vulnerable", retpolines и IBPB перед каждым возвратом в
  # userspace: на Zen 2 это 5-15% однопоточной производительности.
  # Цена — Spectre/Meltdown больше не глушатся. Существующие в nixpkgs
  # mitigations=off патчи (kvm, spectre) с этой опцией несовместимы —
  # они не включаются, ошибок не будет.
  #
  # nowatchdog / nmi_watchdog=0 — убирают из periodic-таймеров две
  # задачи, которые на ноутбуке с включённым ACPI дают постоянные
  # микропаузы в планировщике.
  #
  # nohibernate НЕ указываем: boot.enableHibernate по умолчанию false,
  # и модуль сам добавляет "nohibernate" в cmdline. Дублировать не нужно.
  boot.kernelParams = [
    "rd.luks.uuid=2043fc2a-bcd1-4e68-91e7-91dafdd8c823"
    "mitigations=off"
    "nowatchdog"
    "nmi_watchdog=0"
  ];

  # ---- Файловые системы (1:1 с рабочим /etc/fstab) ----
  #
  # ВАЖНО: у "/" НЕТ опции subvol. Ядро отвергает пустое значение с ошибкой
  #   fsconfig() failed: btrfs: Bad value for 'subvol'
  # и initrd падает с "Failed to mount /sysroot" → emergency shell.
  # Без опций btrfs монтирует default-субволюм, а он здесь subvolid 5
  # (верхний) — ровно то, что нужно. Именно так выглядит рабочий fstab.
  #
  # noatime вместо relatime (который был дефолтом). relatime пишет atime
  # при каждом чтении файла, если с прошлой записи прошло больше часа.
  # На ноутбуке с SSD это постоянные лишние записи в btrfs-лог и метаданные.
  # Аргументы "atime" не нужны — ядро само выберет relatime при noatime
  # для файлов, открытых O_NOATIME, чего достаточно для KWin и браузеров.
  #
  # compress=zstd:3 — btrfs без сжатия работал с Data ratio 1.00.
  # На / лежит 218 ГБ, из них заметная доля — /nix/store и пакеты:
  # сжатый zstd:3 даёт на текстовых файлах и бинарях 25-40%, а распаковка
  # на лету почти бесплатна по CPU. Максимум 1 ГБ RAM на ядро и на
  # одно сжатие — не на файл, то есть много открытых файлов не съедают RAM.
  # Раскладка по сжатию (1 ГБ на поток) по умолчанию 1. В 26.05 есть
  # опция btrfs compression-threshold, но трогать её не нужно.
  #
  # nodatacow на /nix. Магазин /nix и так read-only (nosuid,nodev,ro),
  # контрольные суммы CoW там бесполезны: они только тратят CPU на
  # пересчёт и загрязняют кэш метаданных. Именно так настроен /nix
  # в установщике NixOS, если выбран btrfs без шифрования поверх.
  # ВАЖНО: nodatacow несовместим со сжатием и с шифрованием
  # подфайла. Ошибка монтирования — "cannot set compression and
  # nodatacow". Поэтому /nix монтируется БЕЗ compress.
  #
  # discard (async) вместо fstrim-таймера: на btrfs async discard
  # не блокирует пути записи, в отличие от fstrim раз в неделю.
  # ssd-опция ставится ядром автоматически для вращающихся=false.
  fileSystems."/" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [
      "noatime"
      "compress=zstd:3"
      "discard"
    ];
  };

  fileSystems."/home" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [
      "subvol=home"
      "noatime"
      "compress=zstd:3"
      "discard"
    ];
  };

  # x-initrd.mount NixOS подставляет для /nix сам — в options его указывать
  # не нужно, иначе в fstab он дублируется.
  # nodatacow и compress вместе btrfs НЕ принимает (см. выше).
  fileSystems."/nix" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [
      "subvol=nix"
      "noatime"
      "nodatacow"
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
  #
  # priority = -1: ниже zram (приоритет 100 из modules/memory.nix), поэтому
  # ядро наполняет сначала сжатый своп в RAM и трогает диск только когда
  # zram исчерпан. Файл остаётся страховкой на случай несжимаемых данных.
  swapDevices = [
    {
      device = "/swapfile";
      randomEncryption = true;
      priority = -1;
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
