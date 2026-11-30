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

  # ntsync — примитивы синхронизации Windows в ядре. Proton 11 сам
  # проверяет /dev/ntsync и переключается на них вместо fsync
  # (в wineserver есть строки "/dev/ntsync" и PROTON_NO_NTSYNC),
  # это меньше syscall-ов в CPU-bound играх.
  boot.kernelModules = [ "ntsync" ];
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
  # Митигации спекулятивного исполнения включены (дефолт ядра):
  # mitigations=off убран решением владельца.
  #
  # nowatchdog / nmi_watchdog=0 — убирают из periodic-таймеров две
  # задачи, которые на ноутбуке с включённым ACPI дают постоянные
  # микропаузы в планировщике.
  #
  # nohibernate НЕ указываем: boot.enableHibernate по умолчанию false,
  # и модуль сам добавляет "nohibernate" в cmdline. Дублировать не нужно.
  boot.kernelParams = [
    "rd.luks.uuid=2043fc2a-bcd1-4e68-91e7-91dafdd8c823"
    "nowatchdog"
    "nmi_watchdog=0"
  ];

  # ---- Обход бага amdgpu + KWin Wayland ----
  # В сессиях с Helldivers 2 в журнале было 365 и 693 ошибки
  # "atomic commit failed" (в сессиях без игры — 0 и 1), после чего экран
  # темнел и система зависала. KWIN_DRM_NO_AMS=1 переключает KWin на
  # legacy-вывод без atomic modesetting (KWin: src/backends/drm/drm_gpu.cpp),
  # это официальный обходной путь KWin для проблем с драйвером amdgpu.
  environment.sessionVariables.KWIN_DRM_NO_AMS = "1";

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
  # /nix без отдельных опций сжатия/CoW: по `man 5 btrfs` такие опции
  # действуют на всю ФС от первого смонтированного subvolume — здесь это
  # compress=zstd:3 с корня (проверено: живой /nix смонтирован с compress
  # и без nodatacow). Стору сжатие и чексуммы на пользу: он read-only
  # и верифицируется по хешам.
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
  fileSystems."/nix" = {
    device = "/dev/mapper/luks-2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
    fsType = "btrfs";
    options = [
      "subvol=nix"
      "noatime"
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
  #
  # БЕЗ randomEncryption: корень лежит в LUKS, то есть файл подкачки уже
  # зашифрован вместе с диском. Отдельный dm-crypt со случайным ключом
  # сверху ничего не добавлял, зато давал гонку: маппинг /dev/mapper/swapfile
  # создавался, а systemd его не замечал и висел 90 секунд в ожидании.
  # Поэтому обычный файловый своп без второго слоя шифрования.
  #
  # ВАЖНО после применения: один раз выполнить `sudo mkswap /swapfile`,
  # старая сигнатура записана через шифрованное представление и напрямую
  # не читается. Хибернация не нужна (boot.enableHibernate по умолчанию
  # false), со случайным ключом она бы всё равно не работала.
  #
  # priority = -1: ниже zram (приоритет 100 из modules/memory.nix), поэтому
  # ядро наполняет сначала сжатый своп в RAM и трогает диск только когда
  # zram исчерпан. Файл остаётся страховкой на случай несжимаемых данных.
  swapDevices = [
    {
      device = "/swapfile";
      priority = -1;
    }
  ];

  # ---- Диски ----
  # Диск CachyOS (nvme0n1p2, zfs, 949 ГБ): поддержка ZFS ВЫКЛЮЧЕНА —
  # всё нужное со старого пула уже достали.
  #
  # Вернуть: добавить "zfs" в boot.supportedFilesystems ниже, пересобрать,
  # перезагрузиться. hostId и forceImport=false в host.nix оставлены:
  # без ZFS они ничего не делают, при возврате вспоминать их не надо.
  # В nixpkgs 26.05 достаточно "zfs" в boot.supportedFilesystems — модуль
  # zfs.nix сам подберёт boot.zfs.modulePackage под текущее ядро.
  #
  # Монтирование старого диска (только чтение):
  #   sudo zpool import -o readonly=on -o altroot=/mnt/oldhome -f zpcachyos && sudo zfs load-key zpcachyos && sudo zfs mount -o ro zpcachyos/ROOT/cos/home
  #   sudo zpool export zpcachyos   # размонтировать
  boot.supportedFilesystems = [ "btrfs" "vfat" "ext4" "exfat" "ntfs" "fuseblk" ];
}
