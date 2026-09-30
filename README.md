# NixOS-config — конфигурация ThinkPad

Документ для ИИ-агентов и для человека, который полезет чинить. Основная ценность —
раздел [Подводные камни](#5-подводные-камни): почти все грабли уже собраны.

**Статус:** рабочая система. Миграция с CachyOS завершена: оформление Plasma,
настройки рабочего стола, терминалы и глобальный промпт opencode перенесены;
личные данные (NAS, Steam, сборки Minecraft) скопированы в домашний каталог.
Старый диск CachyOS на ZFS больше не нужен для работы — только как источник.

**Начать с этого, если ты агент:**

1. Раздел 3 — граница «декларативно / императивно», без неё легко
   испортить конфиг
2. Раздел 5.13 — грабли переноса Plasma, там почти всё непредсказуемое
3. Раздел 4 — протокол сборки, нарушать нельзя (диск зашифрован)
4. Раздел 5.1 — flake видит только git-файлы, без `git add` новый модуль
   не попадёт в сборку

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
  services.nix                ssh, tailscale, docker, avahi, fstrim, ananicy, tuned-ppd
modules/
  desktop/default.nix         Plasma 6, SDDM, bluetooth
  desktop/kde.nix             оформление Plasma с CachyOS (темы + разовый посев конфигов)
  desktop/assets/kde/         10 конфигов Plasma, скопированных с CachyOS
  desktop/assets/aurorae-se7enaero/   тема окон Aurorae Se7enAero (12 файлов)
  desktop/assets/cachyos-lnf/          look-and-feel "Main" с CachyOS
  desktop/assets/Se7enAeroStyle/      plasma-тема Aero (запасная, не активна)
  desktop/assets/Se7enAero/           global theme Aero (запасная, не активна)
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
  home/sync.nix               пользовательский сервис syncthing
  home/opencode.nix           глобальный промпт opencode (AGENTS.md)
  home/assets/opencode/       AGENTS.md
  home/{fish,kitty,alacritty,git}.nix   dotfiles
```

**Правило:** один файл — одна тема. Новую настройку не вставляй в `default.nix`,
если ей есть тематический модуль.

### Что декларативно, а что нет — граница проходит здесь

Это главное, что надо понимать про этот репозиторий. Смешивать две модели нельзя.

| Слой | Как | Где | Пример |
|---|---|---|---|
| **Система** | декларативно, всегда | `hosts/`, `modules/*.nix` | ядро, диски, пакеты, сервисы |
| **Темы Plasma** | декларативно, всегда | `modules/desktop/assets/*` | Aurorae, look-and-feel, plasma-тема |
| **Конфиги Plasma** | **императивно, один раз** | `modules/desktop/assets/kde/` → `~/.config` | `kdeglobals`, `kwinrc`, панели, хоткеи |
| **dotfiles терминалов** | декларативно, симлинками | `modules/home/*.nix` | fish, kitty, alacritty, git |
| **Личные данные** | **императивно, в git не входят** | `~/NAS`, `~/.local/share/Steam`, `~/.local/share/PrismLauncher` | игры, сборки, музыка, KeePass, Obsidian |
| **Секреты** | **императивно, в git не входят** | `~/.ssh`, `~/.config/*/accounts.json` | SSH-ключи, токены Minecraft |

**Почему конфиги Plasma императивные, а остальное декларативное.** Plasma
постоянно пишет в свои файлы: перетащил панель — `plasmashellrc` изменился,
сменил тему — `kdeglobals`, переместил окно — `kwinrc`. Настоящая
декларативность (симлинк в `/nix/store` через `xdg.configFile`) тут ломает
работоспособность: файл в store read-only, и Plasma падает при записи. Поэтому
конфиги **копируются один раз** — при первом входе на новой системе, — а дальше
принадлежат пользователю. `nixos-rebuild` их не трогает. Темы, наоборот,
декларативны: Plasma их только читает.

**Где лежат данные и почему их нет в git.** `~/NAS` (7.5 ГБ) синхронизируется
Syncthing'ом; `~/.local/share/Steam` — 137 ГБ библиотека игр;
`~/.local/share/PrismLauncher` — 25 ГБ, 15 сборок Minecraft. Git для них не
предназначен и не используется. Агент не должен пробовать их коммитить,
синхронизировать через nix или переносить в `modules/`.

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

**Шаг 3 идёт БЕЗ `sudo`, шаг 4 — только с `sudo`.** Это не опечатка:

```bash
# сборка: обычный пользователь, результат в /nix/store
nix build '.#nixosConfigurations.thinkpad.config.system.build.toplevel' --no-link

# применение: нужен root, меняется /nix/var/nix/profiles
sudo nixos-rebuild switch --flake .#thinkpad
```

**Грабля: `nixos-rebuild switch` без `sudo` падает в самом конце**, после
успешной сборки:

```
error: creating symlink "/nix/var/nix/profiles/system-16-link.tmp-…"
  -> "/nix/store/…-nixos-system-…": Permission denied
```

Всё собралось, ошибка только в создании профиля. Агент не может ввести пароль
за пользователя — надо честно сказать «сборка готова, нужен root» и отдать
команду, а не пытаться обойти через `NIX_REMOTE` или другие трюки.

**Агент не может сам выполнить шаг 4.** `sudo` требует пароль. Обязательно
передай пользователю готовую команду, а не говори «перезапусти систему».

**Для фоновых заданий используй `setsid`** — иначе процесс умирает вместе с
терминалом агента (воспроизведено на практике, см. граблю #35):

```bash
setsid nohup ./migrate.sh > /tmp/migrate.log 2>&1 < /dev/null & disown
```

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

Диск `nvme0n1p2` с пулом `zpcachyos` — старая установка CachyOS. **Миграция с него
завершена**: конфиги Plasma, темы, dotfiles и данные скопированы. Диск теперь
нужен только как архив — заглянуть в старую систему, если понадобится что-то
достать, чего нет в репозитории.

Модуль в системе есть, автоимпорта нет. Пул **зашифрован** и помечен hostid
чужой системы, поэтому нужны `-f` и `zfs load-key`. Полный разбор граблей —
[раздел 5.11](#511-zfs-диск-cachyos-zpcachyos).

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

**Что уже перенесено с диска** (чтобы не искать второй раз):

| Что | Куда | Объём |
|---|---|---|
| Конфиги Plasma (10 файлов) | `modules/desktop/assets/kde/` | 40 КБ |
| Aurorae Se7enAero | `modules/desktop/assets/aurorae-se7enaero/` | 352 КБ |
| Global theme Main | `modules/desktop/assets/cachyos-lnf/` | 43 КБ |
| Плазменная тема + global theme (запасные) | `modules/desktop/assets/` | 6,9 МБ |
| `AGENTS.md` (промпт opencode) | `modules/home/assets/opencode/` | 3,2 КБ |
| `~/NAS` | `~/NAS/` | 7,5 ГБ |
| Steam-библиотека | `~/.local/share/Steam/steamapps/` | 137 ГБ |
| Сборки Minecraft (15 шт.) | `~/.local/share/PrismLauncher/` | 25 ГБ |

**Что НЕ перенесено и переносить уже не нужно:** `.cache` (14 ГБ), `shadercache`
(8 ГБ — шейдеры под Vega протухнут), `.arduino15` (5,2 ГБ), `.var` (2,8 ГБ),
`.npm` (439 МБ), 13 дублей Proton (Steam поставит свои).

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
| `services.tuned.power-profiles-daemon` | — | отдельного PPD у tuned нет, профили даёт `services.tuned.ppdSupport` — см. [5.14](#514-профили-питания-tuned-ppd-а-не-power-profiles-daemon) |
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

### 5.6 Home Manager владеет dotfiles — но НЕ конфигами Plasma

`~/.config/fish/`, `~/.config/kitty/`, `~/.config/alacritty/`, `~/.config/git/`
— **симлинки в `/nix/store`**. Файлы read-only. Прямая правка молча
игнорируется: ты правишь копию, которая перезаписывается при следующем switch.

**Правь `modules/home/*.nix`.** При конфликте HM оставит твой файл с суффиксом
`.hm-backup` (настроено в `modules/home/default.nix`).

**⚠ Исключение: `~/.config/kdeglobals`, `kwinrc`, `plasmashellrc`,
`plasma-org.kde.plasma.desktop-appletsrc`, `kglobalshortcutsrc` и остальные
конфиги Plasma — НЕ симлинки, а обычные записываемые файлы.** Они копируются
один раз при первом входе, и дальше принадлежат пользователю. Plasma обязана
в них писать, симлинк в store её бы сломал. Правь `modules/desktop/assets/kde/`
и пересобирай — **но** `nixos-rebuild` существующие файлы не перезапишет,
сработает только для ещё не существующих. Полная таблица слоёв — в разделе 3.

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
feature version `5000` = OpenZFS 2.2). Миграция с него завершена, диск остался
как архив. Модуль ZFS в систему встроен, но пул **никогда не импортируется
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

✅ **Настройки перенесены.** Это была первая задача миграции, выполнена:
10 конфигов Plasma скопированы в `modules/desktop/assets/kde/` и сеются
в `~/.config` при первом входе (см. 5.13). Темы перенесены в
`modules/desktop/assets/` и ставятся декларативно.

Что изменилось против CachyOS и почему:

| Что | CachyOS | NixOS | Причина |
|---|---|---|---|
| Рабочих столов | 5 | **3** | в `kwinrc` на CachyOS было `Number=3`; 5 столов — из старого монолита, не из реального конфига |
| Иконка «Пуск» | `org.cachyos.hello` | `org.kde.plasma.desktop` | иконки CachyOS в nixpkgs нет |
| Разрешение | 1536×864 (масштаб 125 %) | 1920×1080 (масштаб 1) | `Xwayland Scale` сброшен Plasma в 1; длины панелей в конфиге надо поправить под новое разрешение |
| Кисти мыши | по ID устройств в `kcminputrc` | как есть | ID устройств у ноутбука те же |

Проверка, что перенос удался:
```bash
grep -B4 lastScreen ~/.config/plasma-org.kde.plasma.desktop-appletsrc  # должно быть 0, не -1
grep theme ~/.config/kwinrc | grep aurorae                            # Se7enAero
wc -l ~/.config/kglobalshortcutsrc                                    # ~290 строк хоткеев
```

Если нужно вернуть исходные настройки CachyOS: удалить `~/.config/kde*`,
`~/.config/plasma-*` и сделать `nixos-rebuild switch` — конфиги посеются заново.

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

### 5.13 Plasma: перенос конфигов с CachyOS (самая дорогая секция)

Настройки Plasma переносились со старой системы. Все грабли ниже были
воспроизведены на практике, а не взяты из документации.

**#28. ⚠️ ГЛАВНАЯ ГРАБЛЯ: `lastScreen` в `plasma-org.kde.plasma.desktop-appletsrc`
определяет, на каком экране живёт панель. Убрал — панели исчезли.**

```ini
[Containments][118]        # панель «Пуск»
formfactor=2               # 2 = Bottom
immutability=1
lastScreen=0               # ← ЭТА СТРОКА ДЕРЖИТ ПАНЕЛЬ НА ЭКРАНЕ
location=4
plugin=org.kde.panel
```

При загрузке Plasma проставляет `lastScreen=-1` — «нет экрана». Панель
существует в конфиге, все виджеты на месте, но **ничего не рисуется**. Никакой
ошибки в логах, `systemctl list-units` чист. Выглядит как «конфиг сломан»,
хотя он валиден.

```bash
# Проверка: -1 означает «панель не на экране»
grep -B4 lastScreen ~/.config/plasma-org.kde.plasma.desktop-appletsrc
```

Воспринимать `lastScreen` как «мусор» нельзя — это не позиция иконки, а
привязка к монитору. Аналогично `ItemGeometries-*` в контейнере рабочего
стола: там действительно геометрия, но `lastScreen` в контейнерах панелей и
рабочего стола — обязателен.

**#29. `cp -r ${./assets/Тема} dest/` в derivation даёт `dest/<хеш>-Тема`,
а не `dest/Тема`.** Тема молча не устанавливается, Plasma её не находит, и
симптом выглядит как «настройки не применились».

Причина: внутри сборки путь флака превращается в store-путь, последний
компонент которого — `<хеш>-Тема`. Правильно копировать **содержимое**:

```nix
# ✗ неверно
cp -r ${./assets/Se7enAeroStyle} "$out/share/plasma/desktoptheme/"
# → desktoptheme/8whc5vbfg3flx48cyn35n04mvnqam4hx-Se7enAeroStyle/

# ✓ верно
cp -r ${./assets/Se7enAeroStyle}/. "$out/share/plasma/desktoptheme/Se7enAeroStyle/"
```

Проверка после сборки:
```bash
find /nix/store/*-Se7enAeroStyle/share -maxdepth 4 -mindepth 4
```
Имя последнего компонента должно быть ровно `Se7enAeroStyle`, без хеша.

**#30. `xdg.configFile` для Plasma ломает её работу.** Симлинк в
`/nix/store` read-only, а Plasma пишет в эти файлы постоянно. Нужен
`home.activation` с копированием — см. границу слоёв в разделе 3.

**#31. Версию Aurorae-темы Se7enAero нельзя брать из GitHub.** В репозитории
автора лежит **другая сборка**: `decoration.svgz` 3 584 байта вместо
`decoration.svg` 217 657 байт. Разница в 60 раз, симптом — рамки окон
полностью прозрачные вместо полупрозрачных. Версии в `metadata.desktop`
одинаковые (0.3), так что по версии не отличить. В kde-look за темой
стоит антибот, автоматическая загрузка оттуда тоже ненадёжна. Решение —
`modules/desktop/assets/aurorae-se7enaero/`, ровно те файлы, что стояли
на CachyOS.

Проверка подмены темы:
```bash
ls -la /nix/store/*-Se7enAero*/share/aurorae/themes/Se7enAero/decoration.*
# ожидается decoration.svg на 217 657 байт
```

**#32. Числовой ID контейнера рабочего стола Plasma назначает САМА и он
меняется между сборками.** Контейнер был `117` на CachyOS, Plasma создала
`136`. Конфиг с чужим ID **молча игнорируется**: панели приехали, обои — нет.

```bash
grep -E '^\[Containments\]\[[0-9]+\]$|^\[ScreenMapping\]' \
  ~/.config/plasma-org.kde.plasma.desktop-appletsrc
```

**Вывод:** секцию `[Wallpaper]` в applet-конфиге нельзя считать надёжным
местом для обоев. Обойти можно только скриптом через D-Bus, который ищет
контейнер сам (`desktops()[0]`), либо вовсе не управлять обоями из Nix —
владелец сознательно оставил их интерфейсу (решение зафиксировано в
`modules/desktop/kde.nix`).

**#33. Глифы Nerd Font могут молча вырезаться из Nix-файла.** В
`modules/home/fish.nix` строки `set -l folder_icon ""` выглядели как
правильные, но иконки были пустыми:

```
было:  set -l folder_icon ""          # ни одного байта глифа
стало: set -l folder_icon "\uf115 "   # nf-fa-folder
```

Промпт работал, просто без иконок. Кодпоинты CachyOS-конфига:
`U+F115` папка, `U+F02A2` git, `U+F0627` лямбда, `U+F0159` ошибка.

Проверка после правки:
```bash
grep -n "_icon" modules/home/fish.nix | cat -A     # глиф виден как M-oM-^DM-^U
```

**#34. `rsync -a src/ dest` при уже существующем `dest` создаёт вложенность.**
`rsync -a SRC/NAS ~/NAS` кладёт данные в `~/NAS/NAS`, а не в `~/NAS`. Итог:
папки `~/NAS/NAS/Music`, `~/Steam/.../common/common`, `~/Проекты/Проекты`.
Ни rsync, ни cp об этом не предупреждают, ошибок ноль.

```bash
# Проверка вложенности — пусто значит чисто
cd ~ && for p in NAS "Поиск Работы" "Проекты" go DeltaDesign; do
    [ -d "$p/$(basename "$p")" ] && echo "ВЛОЖЕНА: $p"
done
```

**Правильный вызов для переноса данных** (обход 34-го и 11-го граблей):

```bash
rsync -a --partial --info=progress2 "$SRC/dir/" "$DST/dir/"   # слэш в конце обязателен
```

`--partial` даёт докачку без перезаписи, `--info=progress2` — живой прогресс.
**Фоновый процесс надо отвязывать от сессии**, иначе он умирает вместе с
терминалом:

```bash
setsid nohup ./script.sh > /tmp/out.log 2>&1 < /dev/null & disown
```

Проверка, что он жив: `ps -eo args | grep -c "[r]sync -a"`. Считать через
`pgrep -f` нельзя — он совпадает сам с собой.

**#35. `rsync -a` не сохраняет жёсткие ссылки (`-H`), и Steam-библиотека
раздувается.** На CachyOS `steamapps/common` занимал 74 ГБ (du считает
жёсткие ссылки один раз), после переноса — 137 ГБ. Игры работают, место
есть; при желании освободить:

```bash
find ~/.local/share/Steam -type f -links +1 -exec unlink {} +
```

---

### 5.14 Профили питания: tuned-ppd, а не power-profiles-daemon

**Коротко:** ползунок «Профиль энергопотребления» в Plasma (Системные настройки →
Питание и батарея) говорит по D-Bus с именем `org.freedesktop.UPower.PowerProfiles`.
На CachyOS это имя занимал **tuned-ppd** из пакета `tuned`, а в NixOS мы повторяем
то же самое. Настройка живёт в `hosts/thinkpad/services.nix`:

```nix
services.tuned = { enable = true; ppdSupport = true; ... };
```

`ppdSupport = true` поднимает `tuned-ppd.service` (`wantedBy = ["graphical.target"]`),
то есть у ползунка появляется и автозапуск, которого у самого PPD в nixpkgs нет.

**Откуда это известно.** В `fish_history` старой системы (`/mnt/oldhome/home/…`,
строки 13–31, февраль 2026) сначала стоял `paru -S power-profiles-daemon` +
`systemctl enable --now power-profiles-daemon` — не помогло, и только потом
`sudo pacman -S tuned tuned-ppd`. То есть PPD на этой машине не работал никогда.

**Почему power-profiles-daemon.enable = true в NixOS не даёт ползунка:**

| Причина | Проверка |
|---|---|
| Модуль nixpkgs ставит пакет, но **не добавляет `wantedBy`** | `systemctl is-enabled` → `linked`, в `graphical.target.wants/` симлинка нет |
| В пакете PPD из nixpkgs **нет** udev-правила `60-power-profiles-daemon.rules` | `ls $store/lib/udev/rules.d/` → каталога нет; на Arch оно и поднимает демон по событию питания |
| D-Bus-активация не работает | `/etc/dbus-1/system-services/` отсутствует; Plasma получает `activation request failed: unknown unit` |
| PPD 0.30 умеет только `intel_pstate`, `amd_pstate`, ACPI `platform_profile` | строки в бинарнике `ppd_driver_{intel,amd}_pstate_probe`, `..._platform_profile_probe` |
| `amd_pstate` ядро не грузит | CPU family 17h model 0x18 → в `amd-pstate.c` условие `x86_model < 0x30` даёт `-EOPNOTSUPP` (сообщение `pr_debug_once`, в journal его **нет**) |
| ACPI platform_profile отсутствует | `/sys/firmware/acpi/platform_profile` нет, хотя `CONFIG_ACPI_PLATFORM_PROFILE=y` и `thinkpad_acpi` загружен |

Плюс модуль `services.tuned` содержит **assertion**: `services.power-profiles-daemon.enable`
должен быть `false`, иначе сборка упадёт. Поэтому PPD в конфиге не упоминается.

**Профили свои, а не стоковые tuned.** Стоковые `powersave` / `balanced` /
`throughput-performance` работают через `energy_performance_preference` (EPP), а его на
`acpi-cpufreq` не существует — профили процилировались бы в никуда. Свои профили
(`services.tuned.profiles`) пишут `governor`, а синтаксис `governor=a|b` у tuned означает
«взять первый доступный»; здесь доступны только `performance` и `schedutil`.

**Потолок 2.3 ГГц не лечится настройкой.** `scaling_max_freq = 2300000` при
`cpuinfo_max_freq = 4000000` — это ACPI-`_CPC` прошивки (BIOS `R11ET50P 1.30`), governor
выше не прыгает. Настоящие 3.9 ГГц появятся только если Lenovo добавит CPPC в BIOS.

Проверка (после сборки):

```bash
systemctl status tuned tuned-ppd          # оба active
tuned-adm active                          # имя применённого профиля tuned
powerprofilesctl get                      # тоже работает: имя D-Bus общее
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor
```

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
| **Конфиги Plasma — императивные, темы — декларативные** | Plasma пишет в свои файлы постоянно; симлинк в store её ломает. Подробно — граница слоёв в разделе 3, грабли #30 и #32 |
| **Обои и иконка «Пуск» не управляются из Nix** | сознательное решение владельца: удобнее через System Settings. Плюс ID контейнера рабочего стола Plasma назначает сама |
| **Aurorae Se7enAero лежит в `assets/`, а не качается `fetchurl`** | в GitHub автора лежит другая сборка (3.5 КБ вместо 217 КБ), в kde-look антибот. Проверено — грабля #31 |
| **Steam-библиотека и сборки Minecraft в git не входят** | 137 ГБ и 25 ГБ данных. Nix для них не предназначен, NAS синхронизируется Syncthing'ом |
| **Syncthing начинается с чистого листа** | на старой системе было 4 конфига с разными Device ID и несовпадающими ID папок; чистая инициализация надёжнее переноса |
| **SSH-ключи и токены не в конфиге** | императивно, в `~/.ssh` и `~/.local/share/PrismLauncher/accounts.json` |

---

## 8. Секреты

В репозитории нет и не должно быть: SSH-ключей, GPG, баз KeePass, токенов, паролей,
cookies, истории shell. Всё живёт только в `~/.ssh` и `~/.config`.

**Где лежат секреты после миграции:**

| Что | Путь | Права |
|---|---|---|
| SSH-ключ | `~/.ssh/id_ed25519` | `600` |
| KeePass + резервные ключи | `~/NAS/KeePass/` (синхронизируется Syncthing) | `700` на папку |
| Aegis-бэкапы 2FA | `~/NAS/KeePass/Aegis/` | `600` |
| Токены Minecraft | `~/.local/share/PrismLauncher/accounts.json` | `600` |

**Все четыре лежат вне репозитория** — либо в `~/NAS` (вне git), либо в
`~/.ssh` и `~/.local/share`. Проверять перед коммитом:

```bash
git status --short | grep -iE 'ssh|accounts|keepass|\.kdbx|aegis' && echo "СТОП"
```

**Исключение:** в `modules/home/git.nix` зашиты `userName = "Advokat-Babayki"` и
`userEmail = "hdp58804@gmail.com"` — это публичные данные в истории git, оставлены
намеренно для коммитов конфигурации. Пароль пользователя НЕ в конфиге:
задаётся один раз через `sudo passwd advokat_babayki` и живёт в `/etc/shadow`.

Функция `proxy.fish` из старого конфига **не перенесена** — ссылалась на путь к
базе KeePass.

**Про `modules/desktop/assets/` (~7 МБ тем):** это сторонние темы Se7enAero,
Se7enAeroStyle и Aurorae — лицензия GPL-2.0+, автор LinLinXZA, они в репозитории
по необходимости (собираются в `runCommand`, чтобы Plasma их нашла). Персональных
данных среди них нет. Лишние 4,7 МБ `Se7enAeroStyle` и 2,2 МБ `Se7enAero` не
активны — на CachyOS применялась Breeze; их можно удалить, если владелец не
собирается переключаться на Aero-темы.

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

### Проверка Plasma после миграции

```bash
# Панели видимы (lastScreen=0, не -1) — главная проверка
grep -B4 lastScreen ~/.config/plasma-org.kde.plasma.desktop-appletsrc
grep -c '^\[Containments\]' ~/.config/plasma-org.kde.plasma.desktop-appletsrc   # 3: рабочий стол + 2 панели

# Тема окон Aurorae на месте
grep -A3 'org.kde.kdecoration2' ~/.config/kwinrc
ls ~/.local/share/aurorae/themes/Se7enAero/decoration.svg                          # 217 657 байт

# Global theme установилась под правильным именем (без хеша!)
ls -d ~/.local/share/plasma/look-and-feel/Main                                    # да
ls ~/.local/share/plasma/look-and-feel/ | grep -E '^[0-9a-f]{32}-' && echo "БАГ: каталог с хешем" || echo "ок"

# Хоткеи и обои
wc -l ~/.config/kglobalshortcutsrc                        # ~290
grep Image ~/.config/plasma-org.kde.plasma.desktop-appletsrc

# Профиль питания: tuned-ppd держит D-Bus-имя PPD, ползунок живой
systemctl is-active tuned tuned-ppd                       # active active
tuned-adm active
powerprofilesctl get                                      # power-saver|balanced|performance
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor
```

### Проверка переноса данных

```bash
du -sh ~/NAS ~/.local/share/Steam ~/.local/share/PrismLauncher 2>/dev/null
ls ~/.local/share/PrismLauncher/instances | wc -l             # 15 сборок
# вложенность (грабля #35) — должно быть пусто
cd ~ && for p in NAS "Поиск Работы" "Проекты" go DeltaDesign \
  .local/share/Steam/steamapps/common; do
    [ -d "$p/$(basename "$p")" ] && echo "ВЛОЖЕНА: $p"
done
```

---

## 10. Чего конфиг НЕ делает намеренно

- Не автоимпортирует zfs-пул `zpcachyos` при загрузке — монтируется вручную
  одной строкой (см. раздел 4 и 5.11), только read-only, ключ вводится вручную
- Не управляет обоями, иконкой «Пуск» и закреплёнными приложениями Plasma.
  Это сознательное решение владельца: эти вещи удобнее менять через System
  Settings, чем через конфиг. Обои и ID контейнера рабочего стола Plasma
  назначает сама (грабля #32), поэтому декларативное управление ими
  ненадёжно. Иконка «Пуск» и закреплённые приложения в Nix не описаны
- Не накладывает конфиги Plasma при каждом `rebuild`. Они сеются **один раз**,
  при первом входе; дальше принадлежат пользователю (граница слоёв — раздел 3,
  грабля #30)
- **Не хранит в репозитории личные данные**: `~/NAS`, Steam-библиотека,
  сборки Minecraft, KeePass, SSH-ключи, токены. Git для них не используется;
  NAS синхронизируется Syncthing'ом. Пакеты приложений при этом в конфиге
  есть — объявлены, но данные остаются в `~/`
- Не настраивает Niri (конфиг был в монолите, отказ от него осознанный)
- Не настраивает сканирование: пакета `printscan` нет в 26.05 (есть `cups` + `hplip`)
- Не включает `syncthing` как **системный** сервис — он пользовательский
  (`modules/home/sync.nix`), стартует сам вместе с сессией, `systemctl --user
  enable` вручную больше не нужен. Конфиг Syncthing намеренно
  удалён: на старой системе их было четыре с разными Device ID, и чистый
  старт надёжнее переноса. Инициализируется заново, как новое устройство
- Не задаёт пароль пользователя — ставится через `passwd`
- Не включает `services.xserver` — конфликтовал бы с Plasma 6 Wayland
- Не включает `services.resolved` — DNS раздаёт NetworkManager. Это ломает
  только необязательное правило polkit внутри модуля Throne (5.12), на сам
  TUN-режим не влияет
- Не переносит Throne на `nixpkgs-unstable` (1.2.4) — модуль стабильной
  ветки несовместим с переименованием `Core` → `ThroneCore` (5.12)
- Не переносит Minecraft в конфиг. Пакет `prismlauncher` объявлен, сборки
  (25 ГБ, 15 штук) лежат в `~/.local/share/PrismLauncher` и обновляются
  пользователем через сам лаунчер
