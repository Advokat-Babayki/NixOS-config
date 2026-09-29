# NixOS-config — конфигурация ThinkPad

Документ для ИИ-агентов и для человека, который полезет чинить. Основная ценность —
раздел [Подводные камни](#подводные-камни): почти все грабли уже собраны.

**Статус:** рабочая система, пересобрана из монолита в модули. Собрано, применено, проверено.

---

## 1. Что это

| | |
|---|---|
| Хост | ThinkPad, hostname `AdvokatThinkPad` |
| CPU / GPU | Ryzen 7 3700U / Radeon Vega Mobile (`amdgpu`) |
| RAM | 7.5 GiB — **мало, см. про `--max-jobs`** |
| Диск | NVMe SSD 931 GiB (`sda`) |
| ОС | NixOS 26.05 (релиз «Yarara»), nix 2.34.8 |
| Ядро | **7.2.8 из nixos-unstable** (не LTS 6.18 из 26.05) |
| ZFS | модуль 2.4.4 встроен; пул `zpcachyos` (старый CachyOS) монтируется **вручную и только read-only** |
| DE | KDE Plasma 6 на Wayland + SDDM |
| Оболочка | fish |
| Загрузчик | systemd-boot 260.4, Secure Boot **выключен** |
| Шифрование | LUKS на корне, **один пароль** |
| Репозиторий | `github.com/Advokat-Babayki/NixOS-config` |

Исходно конфигурация была монолитным `configuration.nix` на 658 строк, мигрировала с
CachyOS. Затем предыдущий агент снёс её, оставив пустой `flake.nix` и 63 невалидных
имени пакетов. Текущая структура написана заново на основе проверенной
`/etc/fstab` и валидного списка пакетов из истории git.

---

## 2. Разметка диска

```
sda
├─sda1   vfat        1G     /boot         UUID 35DD-6A9C
├─sda2   crypto_LUKS 921G  ─┐             UUID 2043fc2a-bcd1-4e68-91e7-91dafdd8c823
│  └─luks-2043fc2a-…  btrfs 921G  /      внутренний btrfs UUID 4d68dbbd-…  (НЕ используется)
│                         ├─ subvol 5    (верхний) → /
│                         ├─ subvol 256  → /home
│                         └─ subvol 257  → /nix   (x-initrd.mount)
└─sda3   crypto_LUKS 8.8G   НЕ ИСПОЛЬЗУЕТСЯ

/swapfile  8 GiB   внутри расшифрованного корня, монтируется как loop0
nvme0n1p2  zfs 949G         диск CachyOS — ZFS включён, монтируется вручную
```

### Три критичных факта о дисках

1. **`2043fc2a-…` — это UUID LUKS-контейнера, а не btrfs.** В `fileSystems` указывается
   `/dev/mapper/luks-2043fc2a-…`, а не `/dev/disk/by-uuid/2043fc2a-…`. Монтировать
   LUKS-UUID как btrfs нельзя — установщик так пишет только в связке с
   `boot.initrd.luks.devices`.

2. **`/` — это subvolid 5 (верхний субволюм), и в конфиге для него НЕТ опций
   монтирования.** Субволюма с именем `root` не существует, поэтому
   `options = [ "subvol=root" ]` не работает. Но и пустое `options = [ "subvol=" ]`
   **не работает тоже** — ядро отвергает его с
   `fsconfig() failed: btrfs: Bad value for 'subvol'`, initrd падает с
   `Failed to mount /sysroot` и уходит в emergency shell. Правильно: не указывать
   `options` вообще — btrfs сам монтирует default-субволюм, а он здесь и есть
   subvolid 5.

   Это была причина падения 2026-09-28: поколение 20260927 не загрузилось,
   `/sysroot` не смог смонтироваться. Откат — поколение 20260925.

3. **Своп — файл `/swapfile` внутри корня, а не `sda3`.** `sda3` — второй LUKS-контейнер,
   созданный установщиком и никогда не использованный. Если добавить его в
   `boot.initrd.luks.devices`, initrd начнёт спрашивать **второй пароль** ради
   неиспользуемого раздела. **Не добавляй.** Своп неактивен был вплоть до сборки
   этой конфигурации — теперь работает.

---

## 3. Структура репозитория

```
flake.nix                     входы + выход nixosConfigurations.thinkpad
hosts/thinkpad/
  default.nix                 imports, hostname, локаль, TZ, ЯДРО
  hardware.nix                LUKS, btrfs, субволюмы, /swapfile, systemd-boot
  packages.nix                environment.systemPackages
  services.nix                ssh, tailscale, docker, avahi, fstrim, ananicy, tuned
modules/
  desktop/default.nix         Plasma 6, SDDM, bluetooth
  hardware/default.nix        агрегатор → ./amd.nix
  hardware/amd.nix            графика, 32bit, микрокод, firmware
  audio.nix                   PipeWire + WirePlumber
  networking.nix              NetworkManager, firewall
  proxy.nix                   Throne (VPN/VPN-прокси), TUN-режим
  security.nix                sudo, polkit, initrd
  gaming.nix                  Steam, GameMode
  fonts.nix                   Noto, Nerd Fonts
  home/default.nix            пользователь, HM-обвязка
  home/user.nix               точка входа пользователя
  home/{fish,kitty,alacritty,git}.nix   dotfiles
```

**Правило:** один файл — одна тема. Новую настройку не вставляй в `default.nix`,
если ей есть тематический модуль.

---

## 4. Ежедневные команды

```bash
cd ~/NixOS-config

# Правка конфигурации
git add -A                  # ОБЯЗАТЕЛЬНО, см. грабли #1
$EDITOR modules/...

# Сборка (ничего не применяет)
nix build .#nixosConfigurations.thinkpad.config.system.build.toplevel --max-jobs 2

# Применение (без перезагрузки)
sudo nixos-rebuild switch --flake .#thinkpad

# Перезагрузка — НЕ автоматическая
sudo reboot
```

### Протокол сборки — не нарушать

```
1. git add -A                              # flake видит только git-файлы
2. nix flake check --no-build              # быстрая проверка оценки, ~2 мин
3. nix build … --max-jobs 2                # реальная сборка
4. sudo nixos-rebuild switch --flake .#thinkpad
5. sudo reboot                             # ядро применится только тут
```

**Никогда не запускай `switch` до успешного `build`.** Диск зашифрован: ошибка в
initrd = система не грузится.

### Откат

```bash
# В меню systemd-boot при загрузке — стрелки, 10 последних поколений
boot.loader.systemd-boot.configurationLimit = 10

# Или из командной строки:
ls /nix/var/nix/profiles/                     # найди system-N-link
sudo nix-env -p /nix/var/nix/profiles/system-10-link -A nixos-rebuild switch
```

### Обновление

```bash
nix flake update              # ⚠ поднимет unstable-ядро и opencode
nix build … && sudo nixos-rebuild switch --flake .#thinkpad
```

⚠ `nix flake update` двигает **нестабильное ядро**. Если новая версия регрессировала —
зафиксируй конкретный rev в `flake.lock`, а не откатывайся на LTS.

### Доступ к старому диску CachyOS (ZFS)

Диск `nvme0n1p2` с пулом `zpcachyos` — старая установка CachyOS, оттуда берутся
конфиги KDE/Plasma. Модуль в системе есть, автоимпорта нет. Пул **зашифрован**
и помечен hostid чужой системы, поэтому нужны `-f` и `zfs load-key`.
Полный разбор граблей — [раздел 5.11](#511-zfs-диск-cachyos-zpcachyos).

```bash
# Смонтировать (одна строка, порядок шагов менять нельзя)
sudo zpool import -o readonly=on -o altroot=/mnt/oldhome -f zpcachyos && \
sudo zfs load-key zpcachyos && \
sudo zfs mount -o ro zpcachyos/ROOT/cos/home

# Размонтировать и выгрузить
cd ~ && sudo zfs unmount zpcachyos/ROOT/cos/home && \
sudo zfs unload-key zpcachyos && \
sudo zpool export zpcachyos
```

⚠ `altroot` в `import` обязателен. Без него датасет смонтируется в `/home`
поверх твоего домашнего каталога — грабли #26. После монтирования конфиги
лежат в `/mnt/oldhome/home/advokat_babayki/.config` (135 записей, 1.5 ГБ),
права root — нужен `sudo` или копирование наружу.

---

## 5. Подводные камни

### 5.1 Git и flake

**#1. Flake видит только отслеживаемые git файлы.**
Новый файл не попадёт в сборку, пока не сделан `git add`. Ошибка вводит в
заблуждение: `error: Path 'modules/…' does not exist in Git repository`.

**#2. Не коммить, пока не проверил `nix flake check`.** Чистый `git status` не
означает рабочий конфиг.

### 5.2 Синтаксис Nix

**#3. Список без `;` перед многострочной строкой ломает парсер.**
Сообщение указывает на строку, а причина — на предыдущую:

```nix
plugins = [ pkgs.foo ]      # ← нет точки с запятой
interactiveShellInit = ''   # ← ошибка «unexpected '='» УКАЗЫВАЕТ СЮДА
```

Нужно `plugins = [ pkgs.foo ];`. Путает потому, что между атрибутами `;` обычно
не требуется.

**#4. `foldl` больше не существует** — только `foldl'`. Если пишешь генераторы списков.

### 5.3 nixpkgs 26.05 — переименования API

Это основной источник ошибок. Каждая из этих проверена и исправлена в текущем коде:

| Было | Стало | Примечание |
|---|---|---|
| `pkgs.amd-ucode` | `hardware.cpu.amd.updateMicrocode = true` | опция стала **bool**, пакет теперь `microcode-amd` |
| `boot.initrd.checkJournal` | `boot.initrd.checkJournalingFS` | переименование |
| `fonts.fontconfig.cache` | `fonts.fontconfig.cache32Bit` | `cache` больше нет |
| `swapDevices.randomTruncate` | `swapDevices.randomEncryption` | переименование |
| `services.journald.enable` | — | journald всегда включён; лимит через `extraConfig` |
| `services.tuned.power-profiles-daemon` | `services.power-profiles-daemon` | отдельная опция верхнего уровня |
| `programs.lutris.enable` | — | модуля нет, только пакет `lutris` |
| `services.kdeconnect` | — | модуля нет; GUI = `kdePackages.kdeconnect-kde` |
| `plasma6.plasmaShell` | — | вложенной опции нет |
| `pkgs.fish-rainbow` | `fishPlugins.fzf-fish`, `fishPlugins.grc` | пакет удалён |
| `pkgs.nixfmt-rfc-style` | `pkgs.nixfmt` | имена объединены |
| `pkgs.neofetch` | `pkgs.fastfetch` | удалён из nixpkgs |
| `32bit.pvulkan`, `pkgs.i686-linux` | — | 32-бит API убран; `programs.steam` разбирается сам |
| `pkgs.ventoy` | — | помечен небезопасным, **валит `flake check`** |
| `zfs.enable` | `boot.zfs.enabled` | но она **readOnly**, задавать нельзя — см. #16 |
| `zfsPackages` | — | атрибут удалён, есть `boot.zfs.modulePackage` (internal) |
| `-o hostid=0x…` | `-f` | `hostid` не свойство пула, только хоста — #18a |
| `-o canmount=on` | `zfs set canmount` | `canmount` не свойство пула, только датасета — #18b |

### 5.4 Имена пакетов

**#5. KDE-приложения лежат в `pkgs.kdePackages.*`, а не в `pkgs.*`.**
`pkgs.kate`, `pkgs.konsole`, `pkgs.kwin` и ~40 других не существуют.

**#6. Переименования пакетов:**

| Было | Стало |
|---|---|
| `btrfs` | `btrfs-progs` |
| `moby` | `docker` |
| `telegram` | `telegram-desktop` |
| `xdg` | `xdg-utils` |
| `util` | `util-linux` |
| `android` | `android-tools` |
| `claude` | `claude-code` |
| `umu` | `umu-launcher` |
| `kexec` | `kexec-tools` |
| `wlr` | `wlr-randr` |
| `bcache` | `bcache-tools` |
| `kdeconnect` | `kdeconnect-kde` (только в `kdePackages`) |
| `printscan` | не существует |
| `kaccounts` | `kaccounts-integration` |

**#7. `pkgs.attr`, `pkgs.xorg`, `pkgs.nixos` — атрибуты верхнего уровня, не пакеты.**
В список `environment.systemPackages` их класть бессмысленно.

### 5.5 Home Manager ≠ NixOS

Одна и та же программа имеет **разные опции** в системном модуле и в HM. Путаешь —
получаешь `The option … does not exist`.

| Что | NixOS | Home Manager |
|---|---|---|
| alacritty | вложенные `cursor`/`window`/`font` | **`settings`** — свободный TOML |
| kitty | `settings` + `font`/`theme` | **`settings`** — синтаксис kitty.conf |
| fish алиасы | — | **`shellAliases`**, не `interactiveShellAliases` |
| fish оболочка | `shell = pkgs.fish` | опции `shell` **нет** |
| fish функции | — | опции `functions` **нет** — пиши в `interactiveShellInit` |
| fish плагины | список путей | подмодули **`{ name, src; }`** |
| локаль | `i18n.defaultLocale` | опции `home.locale` **нет** |
| git | `programs.git.userName` | **`settings.user.name`**, `settings.alias` |

**#8. `programs.fish.enable` нужно ставить в СИСТЕМНОМ модуле.**
Включение только в HM не удовлетворяет проверку NixOS `ignoreShellProgramCheck`,
если `users.defaultUserShell = pkgs.fish`. Ошибка: *«users.users.X.shell is set to
fish, but programs.fish.enable is not true»*. Симптом: ошибка ещё и для `root`.

**#9. Плагины fish — не пути:**
```nix
plugins = [ { name = "fzf.fish"; src = pkgs.fishPlugins.fzf-fish; } ];
```

### 5.6 Home Manager владеет dotfiles

`~/.config/fish/`, `~/.config/kitty/`, `~/.config/alacritty/`, `~/.config/git/`
— **симлинки в `/nix/store`**. Файлы read-only. Прямая правка молча
игнорируется: ты правишь копию, которая перезаписывается при следующем switch.

**Правь `modules/home/*.nix`.** При конфликте HM оставит твой файл с суффиксом
`.hm-backup` (настроено в `modules/home/default.nix`).

### 5.7 kitty: значения типизированы

**#10. `background_blur` принимает целое число (`0`/`1`), а не `yes/no` и не `1.0`.**
Ошибка: `invalid literal for int() with base 10: 'yes'`. Проверено экспериментально.

Общие правила kitty: числа — числами, булевы — `no`/`yes`, цвета — `#rrggbb`.
Лучше проверять: отрендеренный конфиг прогоняется через
`kitty --config <файл> --dump-commands` и ищется `error`.

### 5.8 Ресурсы и зависания

**#11. Сборка зависает — используй `--max-jobs 2`.**
7.5 GiB RAM, `nix build` без ограничения parallelism выедает память. Наблюдалось:
процесс жив 36 минут, потратил 31 секунду CPU, заблокирован на сокете к
`nix-daemon`. Никаких ошибок, ядро чистое, сеть в порядке, `du` по `/nix/store`
висит >120 s, load 0.22. **Сеть/VPN тут не при чём.**

Если зависло:
```bash
pkill -f "nix build"                 # сбросить клиент
sudo systemctl restart nix-daemon    # сбросить демон
nix build … --max-jobs 2
```

**#12. `exit status 4` на `switch` с `Failed to reload -.mount` — безобидно.**
Юнит `-.mount` остался от старой конфигурации, в новой его нет. Исчезает после
перезагрузки. Проверять надо не код возврата, а:
```bash
systemctl list-units --state=failed    # должно быть пусто
```

### 5.9 Ловушки окружения

**#13. `/etc/nixos/configuration.nix` существует (155 строк) и НЕ используется.**
Это конфиг установщика, оставшийся с прошлой установки. Система управляется
flake'ом из `~/NixOS-config`. Агент может по ошибке отредактировать его. Не надо.

**#14. Ранние проверки в этой сессии делались через `<nixpkgs>` из `NIX_PATH`
(`26.05pre-git`) — это совпадает с целевой веткой, результаты валидны.**

### 5.10 Initrd: ошибка монтирования = система не грузится

**#15. `nix flake check` проходит, `nix build` проходит — и initrd всё равно
может быть нерабочим.** Конфиг валиден на уровне Nix, но монтирование `/`
происходит в initrd, уже под ядром. Ошибка видна только при загрузке.

Симптомы, которые означают «initrd, а не конфиг Nix»:

```
[FAILED] Failed to mount /sysroot.
[DEPEND] Dependency failed for /sysroot/nix.
You are in emergency mode.
```

Пароль LUKS в этом случае принимается, `/dev/mapper/luks-…` находится — значит
дело не в пароле, а в строке fstab или в монтировании.

**Как проверить initrd ДО `reboot`** (initrd — это cpio с zstd-хвостом, первые
512 КБ — микрокод, payload начинается с магии `28 b5 2f fd` на смещении 307200):

```bash
GEN=$(readlink -f /nix/var/nix/profiles/system)          # или nix build .#…toplevel
python3 - <<'EOF'
import sys
d = open(sys.argv[1], 'rb').read()
i = d.find(b'\x28\xb5\x2f\xfd')
open('/tmp/initrd.zst', 'wb').write(d[i:])
EOF
zstd -d -f /tmp/initrd.zst -o /tmp/initrd.cpio
cpio -id --quiet -D /tmp/initrd < /tmp/initrd.cpio
cat /nix/store/*-initrd-fstab          # ← сгенерированный fstab initrd
cat /nix/store/*-initrd-nixos.conf     # ← какие модули грузятся
```

Строка `/` в `initrd-fstab` должна быть ровно такой:
```
/dev/mapper/luks-… / btrfs x-initrd.mount 0 0
```
Если там есть `subvol=` — система не загрузится (см. факт 2 в разделе 2).

**Правило: после любой правки дисков, LUKS, субволюмов или ядра — сначала
распаковать initrd и посмотреть на fstab, и только потом `reboot`.**

### 5.11 ZFS: диск CachyOS `zpcachyos`

Старый системный диск CachyOS на `nvme0n1p2` (949 ГБ, метка `zpcachyos`,
feature version `5000` = OpenZFS 2.2). Нужен, чтобы читать конфиги KDE/Plasma
старой установки. Модуль ZFS в систему встроен, но пул **никогда не импортируется
автоматически** — только вручную и только read-only.

### Рабочие команды (проверены на этой машине)

Монтирование — одна строка, порядок действий менять нельзя:

```bash
sudo zpool import -o readonly=on -o altroot=/mnt/oldhome -f zpcachyos && \
sudo zfs load-key zpcachyos && \
sudo zfs mount -o ro zpcachyos/ROOT/cos/home
```

Размонтирование:

```bash
cd ~ && sudo zfs unmount zpcachyos/ROOT/cos/home && \
sudo zfs unload-key zpcachyos && \
sudo zpool export zpcachyos
```

Три шага на монтирование обязательны в таком порядке: `import` с `altroot` (единственное
место, где `altroot` разрешён) → `load-key` (диск зашифрован) → `mount` в `/mnt/oldhome/home`.

### Структура пула

```
zpcachyos                       encryption aes-256-gcm, keylocation=prompt
└─ROOT                          canmount=off      ← из-за этого -R не работает
  └─cos                         canmount=off
    ├─home                      161G   mountpoint=/home   ← это и нужно
    ├─root                      20.9G  canmount=noauto
    ├─varcache                  9.65G
    └─varlog                    39.9M
zpcachyos/ROOT/cos@pre-restore   снимок
```

### Грабли раздела

**#16. Старый API `zfs.enable` в nixpkgs 26.05 не существует.**

Это самый дорогой грабль: любая документация и любой ИИ-агент по привычке напишет
`zfs.enable = true` + `zfsPackages = …`. Обе опции приводят к отказу:

```
error: The option `zfs' does not exist. Did you mean `ids', `ec2' or `gtk'?
```

Реальные опции живут под `boot.zfs.*`. Посмотреть весь набор:

```bash
nix eval --json '.#nixosConfigurations.thinkpad.options.boot.zfs' --apply builtins.attrNames
```

**#17. `boot.zfs.enabled` и `boot.zfs.modulePackage` задавать НЕЛЬЗЯ.**

`enabled` помечена `readOnly = true` и вычисляется сама: `default = inInitrd || inSystem`,
то есть «если ZFS есть в `boot.supportedFilesystems`». `modulePackage` помечена
`internal = true` и подбирается сама под текущее ядро. Попытка задать любую из них:

```
error: The option `boot.zfs.enabled' is read-only, but it's set multiple times.
```

**Достаточно ровно одной строки** — добавить `"zfs"` в `boot.supportedFilesystems`
в `hosts/thinkpad/hardware.nix`. Модуль `zfs.nix` сам подхватит пакет под ядро.
Никаких `zfsPackages`, никаких `boot.zfs.enabled`.

**#18. ZFS требует `networking.hostId`, и значение нельзя выдумать.**

Без него оценка конфига падает:

```
error: Failed assertions:
- ZFS requires networking.hostId to be set
```

Встроенный дефолт из `profiles/base.nix` (`8425e349`) **не применяется** в этой
конфигурации — проверено, `config.networking.hostId` даёт `null`. Задаём явно в
`hosts/thinkpad/default.nix` значение `ed6a6bb1`.

⚠ **НЕ утверждай, что hostid пула берётся из `/etc/machine-id`. Это неверно,
и на этой машине было опровергнуто фактами.** Установщик CachyOS сгенерировал
пулу **случайный** hostid `7f3a9c21`, не связанный с `machine-id` (`ed6a6bb1…`).
Тот же ноутбук, тот же hostname `AdvokatThinkPad` — но hostid разный.

Поэтому при импорте всегда нужен `-f`:

```
cannot import 'zpcachyos': pool was previously in use from another system.
Last accessed by AdvokatThinkPad (hostid=7f3a9c21)
The pool can be imported, use 'zpool import -f' to import the pool.
```

**#18a. Флага `-o hostid=0x…` НЕ СУЩЕСТВУЕТ.** Очень соблазнительно — сначала
придумаешь, что раз можно задать `keylocation`, то можно и hostid. Нельзя:

```
property 'hostid' is not a valid pool or vdev property
```

`hostid` — свойство уровня **хоста** (его настраивают `genhostid`/`zgenhostid`),
а не пула. Список валидных свойств импорта: `zpoolprops(7)`. Правильный ответ —
`-f`, а не подмена hostid.

**#18b. `-o canmount=on` на импорте тоже не работает** — по той же причине:
`canmount` свойство датасета (`zfsprops(7)`), а `-o` на импорте принимает
только свойства пула:

```
property 'canmount' is not a valid pool or vdev property
```

⚠ **Hostid системы (`ed6a6bb1`) и hostid пула (`7f3a9c21`) не совпадают, и
разрешается это флагом `-f` + `readonly=on`.** В readonly-пуле ZFS не может
переписать метку, поэтому hostid пула остаётся прежним — и `-f` потребуется
при каждом импорте. Это осознанно: менять `networking.hostId` в конфиге на
`7f3a9c21` означало бы пересборку ради значения, которое при `readonly=on`
всё равно не даёт писать в пул.

**#19. `boot.zfs.forceImportRoot` по умолчанию `true` — не оставляй так.**

Дефолт NixOS импортирует при загрузке **любой** найденный ZFS-пул. Для пустого
диска это удобно, для старого пула CachyOS — нет: он начнёт подхватываться сам.
Предупреждение при сборке:

```
evaluation warning: `boot.zfs.forceImportRoot` is using the default value of `true`.
It is highly recommended to set it to `false`, the new default from 26.11 on
```

В конфиге выставлено `boot.zfs.forceImportRoot = false` и
`boot.zfs.forceImportAll = false`. **Не откатывай это «на дефолт»** — с 26.11
дефолтом станет `false` именно по этой причине.

**#20. Версия модуля ZFS обязана совпадать с ядром.**

Ядро берётся из `nixos-unstable` (`unstablePkgs.linuxPackages_latest` → 7.2.8),
а не из стабильного 26.05. Модуль подбирается автоматически, но проверять надо:

```bash
nix eval --raw '.#nixosConfigurations.thinkpad.config.boot.zfs.modulePackage.name'
# → zfs-kernel-2.4.4-7.2.8

nix eval --raw '.#nixosConfigurations.thinkpad.config.boot.kernelPackages.kernel.name'
# → linux-7.2.8
```

Цифры после последнего дефиса обязаны совпадать. Если ядро обновится до версии,
которую ZFS 2.4.4 не собирает, сборка упадёт — тогда
`nix flake update` + пересборка. Ассерция в модуле на случай расхождения версий
модуля и юзерспейса: *«The kernel module and the userspace tooling versions are
not matching, this is an unsupported usecase.»*

**#21. `switch` без `reboot` модуль в ядро НЕ грузит.**

```bash
sudo nixos-rebuild switch --flake .#thinkpad
zpool version
# The ZFS modules cannot be auto-loaded.   ← до перезагрузки
```

Это ожидаемо и безопасно: система жива, просто ZFS ещё не работает. Модуль
попадает в ядро только при старте. **Ошибка `The ZFS modules cannot be
auto-loaded` означает «нужен ребут», а не «сломан конфиг».** Проверять после
перезагрузки.

**#22. Пул зашифрован — без `zfs load-key` монтирование не пройдёт.**

```bash
zfs get -r encryption,keyformat,keylocation,keystatus zpcachyos
# zpcachyos       encryption  aes-256-gcm
# zpcachyos       keylocation prompt
# zpcachyos       keystatus   unavailable
```

Без ключа:

```
cannot mount 'zpcachyos/ROOT/cos/home': encryption key not loaded
```

Ключ общий для всего пула: `keylocation = prompt` задан один раз на корне,
остальные датасеты наследуют (`source = default`). Значит пароль вводится
**один раз** и открывает всё. `keyformat = passphrase` — это пароль, который
вводился при установке CachyOS на графе `zfs-install`. **Это не пароль LUKS
текущей системы NixOS**, их путать нельзя.

Ключ не переживает перезагрузку — после каждого ребута `load-key` нужен заново.
Проверить, открыт ли: `zfs get -r keystatus zpcachyos` → `available`.

Размонтирование должно выгружать ключ из памяти ядра: `zfs unload-key zpcachyos`.

**#23. `altroot` задаётся ТОЛЬКО при импорте.**

Ни `zfs set altroot=…`, ни `-o altroot=…` в `zfs mount`:

```
property 'altroot' can only be set during pool creation or import
```

По man это свойство **пула** (в `zpoolprops(7)`, не в `zfsprops(7)`), и оно
непостоянное — *«valid only while the system is up»*. Значит после каждой
перезагрузки `altroot` надо передавать заново в `zpool import`.

**#24. `zfs mount` НЕ принимает точку монтирования вторым аргументом.**

```
sudo zfs mount -o ro zpcachyos/ROOT/cos/home /mnt/oldhome
# too many arguments
# usage: mount [-j]  /  mount [-flvO] [-o opts] <-a|-R filesystem|filesystem>
```

Точка берётся только из свойства `mountpoint` (или сдвигается на `altroot`
пула). Формы с двумя аргументами в ZFS 2.4.4 нет.

**#25. `-R` при импорте НЕ работает — молча монтирует вхолостую.**

```
sudo zpool import -R /mnt/oldhome -o readonly=on -f zpcachyos
# ошибок нет, но /mnt/oldhome ПУСТ
```

Причина: у родителя `zpcachyos/ROOT/cos` стоит `canmount = off`, а это
*«the file system cannot be mounted»* — запрет жёсткий, а не только
автоматики. `zpool import -R` такой датасет пропускает.

⚠ **`zfs list` врёт в этой ситуации.** Колонка `MOUNTPOINT` показывает
*вычисленное* свойство, а не факт монтирования. Проверять надо так:

```bash
zfs get -H -o value mounted zpcachyos/ROOT/cos/home    # yes / no
findmnt -t zfs                                        # кто реально смонтирован
```

**#26. ⚠️ ГЛАВНАЯ ОПАСНОСТЬ: `zfs mount` без `altroot` перекрывает `/home`.**

Это случилось в этой сессии. `mountpoint` датасета `home` = `/home`, поэтому:

```bash
# ОПАСНО — монтирует датасет ПОВЕРХ твоего домашнего каталога
sudo zfs mount -o ro zpcachyos/ROOT/cos/home
```

Признак, по которому это заметили: `fish` не смог записать историю —

```
Unable to create temporary file '.../fish_historysSxFIXbI34':
Файловая система доступна только для чтения (os error 30)
```

Данные не пропали (датасет смонтирован `ro`, поверх ничего не писалось), но
система на это время осталась без домашнего каталога. **Правило: всегда
задавай `altroot` при импорте и ПРОВЕРЯЙ результат до монтирования:**

```bash
# Должно напечатать /mnt/oldhome/home. Если напечатает /home — НЕ монтируй.
zfs get -H -o value mountpoint zpcachyos/ROOT/cos/home
```

**Отладка:**

```bash
zpool status zpcachyos          # состояние пула
zfs list -r zpcachyos           # структура датасетов
zfs get -r keystatus zpcachyos  # открыт ли ключ
zdb -l /dev/nvme0n1p2           # метка и hostid; работает БЕЗ модуля ZFS
```

`zdb` — userspace-утилита, ей читается hostid пула, если импорт ругается.

**#27. Файлы внутри принадлежат root — агент их не прочитает.**

Даже в read-only пуле права сохраняются: `~/.config` старого пользователя
принадлежит root. Для чтения агентом нужен `sudo`, либо копирование наружу
(`.config` весит 1.5 ГБ, из них полезного — десятки КБ):

```bash
mkdir -p ~/oldcachyos
sudo cp -a /mnt/oldhome/home/advokat_babayki/.config ~/oldcachyos/
```

Где лежат конфиги Plasma/KDE в старой системе:

| Что | Путь | Размер |
|---|---|---|
| Панели, виджеты, Plasma | `~/.config/plasma-org.kde.plasma.desktop-appletsrc` | 16 397 б |
| KWin: 5 рабочих столов, тайлинг, ночная подсветка | `~/.config/kwinrc` | 3 335 б |
| Горячие клавиши | `~/.config/kglobalshortcutsrc` | 25 460 б |
| Общие настройки KDE | `~/.config/kdeglobals` | 4 131 б |
| Dolphin | `~/.config/dolphinrc` | 178 б |
| Тема Plasma | `~/.config/plasmarc` | 77 б |
| Раскладка мониторов | `~/.config/kwinoutputconfig.json` | 2 138 б |
| Данные Plasma (тема, look-and-feel) | `~/.local/share/plasma/` | 3.9 МБ |

⚠ **При переезде на NixOS эти настройки частично потеряны.** Сравнение старого
CachyOS с текущей системой: `kwinrc` 3 335 б против 278 б (5 рабочих столов
против одного, потеряны ночная подсветка и привязки к плагинам),
`appletsrc` 16 397 б против 4 628 б (раскладка панелей), `plasmarc` отсутствует.
Plasma поднимается через `services.desktopManager.plasma6.enable` чистой, без
переноса настроек. Если нужно вернуть — сравнивать файлы и переносить осознанно.

---

### 5.12 Throne: TUN-режим и привилегии (обязательно к пониманию)

**Симптом.** При переключении TUN-режима Throne выскакивает окно:
> Unable to elevate privileges when installed with Nix … please install Throne via
> `programs.throne.enable` and then set the `programs.throne.tunMode.enable` option

**Причина.** Nix store read-only — поставить suid на `share/throne/Core` нельзя
физически. Патч nixpkgs `nixos-disable-setuid-request.patch` поэтому выпиливает
pkexec/suid и делает так: GUI ищет `throne-core` в PATH
(`QStandardPaths::findExecutable`). Нашёл — берёт, не нашёл — показывает это окно.
То есть Throne **полностью зависит** от `security.wrappers.throne-core`.

**Решение (уже применено).** `modules/proxy.nix`:

```nix
programs.throne = {
  enable = true;
  tunMode.enable = true;   # создаёт обёртку
};
```

Модуль создаёт `/run/wrappers/bin/throne-core` — не симлинк, а копию
`security-wrapper` с выставленными capabilities (плюс `cap_setpcap`, который
сервис добавляет сам, чтобы обёртка могла поднять их в ambient-набор):
`cap_net_admin,cap_net_raw,cap_net_bind_service,cap_sys_ptrace,cap_dac_read_search+ep`.
Их ровно ждёт `core-also-check-capabilities.patch` в throne-core, поэтому
процесс поднимается не от root. Источник — `${package}/share/throne/Core`.

**Грабли для агентов:**

- **Никогда не запускать Throne путём до store.** `/nix/store/…-throne/bin/throne`
  работает, но обёртки в PATH нет → то же окно. Только `throne` из
  `systemPackages` или ярлык из меню.
- **`tunMode.enable = false` ≠ «просто без TUN».** Это тихий откат на то самое окно.
- **`tunMode.setuid` оставлен `false` намеренно.** setuid тоже работает, но даёт
  процессу полного root; capabilities безопаснее и достаточно. Трогать, только
  если capabilities не заработали.
- **Правило polkit против лишних запросов к `resolvectl` не сработает** — оно под
  условием `services.resolved.enable`, а DNS у нас ведёт NetworkManager. Не
  поломка: sing-tun в TUN-режиме раздаёт DNS сам. Не пытайся «чинить», включая
  resolved.
- **Версия зафиксирована на stable (1.0.13), и это осознанно.** Модуль в
  `nixpkgs 26.05` жёстко завязан на 1.0.13: он ищет `share/throne/Core` и создаёт
  обёртку с именем `throne-core`. В `nixpkgs-unstable` версия 1.2.4, там бинарь
  переименован в `ThroneCore`, и обёртка названа так же. Подстановка
  `unstablePkgs.throne` через `programs.throne.package` даст **битый симлинк**
  (`throne-core` → `share/throne/Core`, которого в 1.2.4 нет) — придётся вручную
  объявлять `security.wrappers.ThroneCore` и обходить баг модуля. Если 1.2.4
  реально нужна — это осознанный рефакторинг, а не однострочная правка.

**Проверка после `nixos-rebuild switch`:**

```bash
ls -l /run/wrappers/bin/throne-core    # есть, НЕ битый
getcap /run/wrappers/bin/throne-core  # cap_net_admin,cap_net_raw,…+ep
command -v throne                     # путь из systemPackages
```

Если `throne-core` не появился после `switch` — перезапусти сервис вручную
(`sudo systemctl restart suid-sgid-wrappers.service`) или сделай `reboot`.
Обёртки создаёт **oneshot-сервис `suid-sgid-wrappers.service`** при
`sysinit.target`, а не tmpfiles-правила: он каждый раз целиком пересобирает
`/run/wrappers/bin` (атомарно, через временный каталог с последующим
`mv`), поэтому битых симлинков там не бывает — либо обёртки нет вообще,
либо она рабочая. Агент, который «починил конфиг, но `switch` не прогнал»,
должен сказать об этом явно.

---

## 6. Проверка имён пакетов

Не угадывай имена — проверяй. `NIX_PATH` указывает на 26.05, работает оффлайн:

```bash
# Проверить, что атрибут существует и это пакет
nix eval --impure --json --expr '
let p = import <nixpkgs> {};
    n = builtins.attrNames p;
    ok = a: builtins.elem a n && (let v = p.${a}; in builtins.elem "outPath" (builtins.attrNames v));
in { good = ok "btrfs-progs"; bad = ok "btrfs"; }'

# Проверить пакет в kdePackages
nix eval --impure --json --expr '
let k = (import <nixpkgs> {}).kdePackages;
    n = builtins.attrNames k;
    ok = a: builtins.elem a n;
in { has_kate = ok "kate"; }'
```

Частые ложные срабатывания: `p.x or "MISSING"` внутри `let` не спасает — обращение
к удалённому пакету бросает ошибку, а не вернёт дефолт. Обращайся только к
`builtins.attrNames` и фильтруй там.

---

## 7. Решения, которые не менять без причины

| Решение | Почему |
|---|---|
| Один LUKS-контейнер | чтобы спрашивался **один** пароль; `sda3` не трогаем |
| `/swapfile`, не `sda3` | файл внутри корня → один пароль, и он рабочий |
| Ядро из unstable | по требованию владельца; сейчас 7.2.8, стабильная даёт 6.18.54 LTS |
| Только Plasma 6 | Niri-конфиг был в монолите, выбран отказ от него |
| `services.xserver` **выключен** | конфликтует с Plasma 6 Wayland, тянет лишний X |
| `unstablePkgs` только для ядра, ZFS и opencode | остальное — стабильная 26.05; opencode 1.15.10 на stable против 1.18.31 на unstable. ZFS обязан совпадать с ядром |
| zfs-диск CachyOS: поддержка есть, автоимпорта нет | монтируется вручную одной строкой, только read-only. Нужен, чтобы читать старые конфиги KDE |
| `networking.hostId = "ed6a6bb1"` | ZFS требует hostId, встроенный дефолт `8425e349` не применяется (даёт `null`). У пула `zpcachyos` СВОЙ случайный hostid `7f3a9c21` — расхождение снимается `-f` при `readonly=on`, менять значение не нужно |
| `boot.zfs.forceImportRoot = false` | дефолт `true` импортировал бы старый пул при каждой загрузке; с 26.11 дефолтом станет `false` |
| `altroot=/mnt/oldhome` при каждом `zpool import` | свойство непостоянное, живёт только до перезагрузки. Без него датасет `home` монтируется в `/home` и перекрывает домашний каталог |
| `stateVersion = "26.05"` | менять только при осознанной миграции формата |

---

## 8. Секреты

В репозитории нет и не должно быть: SSH-ключей, GPG, баз KeePass, токенов, паролей,
cookies, истории shell. Всё живёт только в `~/.ssh` и `~/.config`.

**Исключение:** в `modules/home/git.nix` зашиты `userName = "Advokat-Babayki"` и
`userEmail = "hdp58804@gmail.com"` — это публичные данные в истории git, оставлены
намеренно для коммитов конфигурации. Пароль пользователя НЕ в конфиге:
задаётся один раз через `sudo passwd advokat_babayki` и живёт в `/etc/shadow`.

Функция `proxy.fish` из старого конфига **не перенесена** — ссылалась на путь к
базе KeePass.

---

## 9. Проверка «всё живо»

```bash
nixos-version                  # 26.05.2026…
uname -r                       # 7.2.8 — ПОСЛЕ перезагрузки
swapon --show                  # 8G
systemctl list-units --state=failed          # пусто
systemctl --user is-active pipewire wireplumber   # оба active
systemctl is-active display-manager          # active (SDDM)
grep background_blur ~/.config/kitty/kitty.conf   # background_blur 1
```

Проверка Throne (нужна, если чинили TUN-режим, см. 5.12):

```bash
ls -l /run/wrappers/bin/throne-core    # есть и не битый
getcap /run/wrappers/bin/throne-core  # cap_net_admin,cap_net_raw,…+ep
command -v throne                     # из systemPackages
```

Проверка ZFS (после перезагрузки, до неё модуль не загружен):

```bash
zpool version                                # без "modules cannot be auto-loaded"
modinfo zfs | head -1                        # zfs version: 2.4.4
lsmod | grep -E '^(zfs|spl)'                 # оба загружены
zpool list                                  # пуст — это правильно, автоимпорта нет
```

⚠ `systemctl is-active pipewire` в **системном** scope покажет `inactive` — это
нормально. PipeWire в NixOS живёт как **пользовательский** сервис.

---

## 10. Чего конфиг НЕ делает намеренно

- Не автоимпортирует zfs-пул `zpcachyos` при загрузке — монтируется вручную
  одной строкой (см. раздел 4 и 5.11), только read-only, ключ вводится вручную
- Не переносит настройки KDE/Plasma со старого CachyOS — Plasma поднята чистой.
  Старые конфиги лежат на диске `zpcachyos` и читаются оттуда; часть настроек
  (5 рабочих столов, ночная подсветка, раскладка панелей) при переезде потеряна —
  сравнение в разделе 5.11, грабли #27
- Не настраивает Niri (конфиг был в монолите, отказ от него осознанный)
- Не настраивает сканирование: пакета `printscan` нет в 26.05 (есть `cups` + `hplip`)
- Не включает `syncthing` как **системный** сервис — он пользовательский
  (`systemctl --user enable --now syncthing`)
- Не задаёт пароль пользователя — ставится через `passwd`
- Не включает `services.xserver` — конфликтовал бы с Plasma 6 Wayland
- Не включает `services.resolved` — DNS раздаёт NetworkManager. Это ломает
  только необязательное правило polkit внутри модуля Throne (5.12), на сам
  TUN-режим не влияет
- Не переносит Throne на `nixpkgs-unstable` (1.2.4) — модуль стабильной
  ветки несовместим с переименованием `Core` → `ThroneCore` (5.12)
