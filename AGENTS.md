# Структура репозитория

Модульный NixOS-конфиг. Одна машина: ThinkPad AdvokatThinkPad (x86_64-linux).

## Зоны

| Зона | Где | Что там |
|---|---|---|
| **Хост** | `hosts/thinkpad/` | Имя, диски, ядро, локаль, Nix, службы, плоские пакеты |
| **Приложения** | `modules/apps/` | Одна программа — один файл (пакет + модуль + настройки) |
| **Дом** | `modules/home/` | Home Manager: `~/.config`, пользователь, его службы |
| **Остальные модули** | `modules/` | Desktop, hardware, audio, fonts, memory, networking, security, unstable |

## Программа/служба → файл

| Что | Где |
|---|---|
| Throne (настройки) | `modules/apps/throne/default.nix` |
| Throne (вендорная копия unstable-модуля) | `modules/apps/throne/upstream-module.nix` |
| Steam, GameMode, nix-ld | `modules/apps/gaming.nix` |
| fish (система + shell + HM) | `modules/apps/fish.nix` |
| git, kitty, alacritty (HM) | `modules/home/{git,kitty,alacritty}.nix` |
| opencode (пакет + xdg-конфиг) | `modules/home/opencode.nix` |
| syncthing (системный пакет + user-юнит) | `modules/home/sync.nix` (модуль системный, импорт из `hosts/thinkpad/default.nix`) |
| Speech Note (ручной flatpak) | `modules/home/speech-note.nix` |
| Учётка, группы | `modules/home/account.nix` |
| openssh, tailscale, docker, avahi, fstrim, ananicy-cpp, flatpak, journald | `hosts/thinkpad/services.nix` |
| tuned, upower | `hosts/thinkpad/tuned.nix` |
| zram, earlyoom, sysctl | `modules/memory.nix` |
| NetworkManager, файрвол, rtw88 | `modules/networking.nix` |
| sudo, polkit | `modules/security.nix` |
| PipeWire, rtkit | `modules/audio.nix` |
| Шрифты | `modules/fonts.nix` |
| Plasma (HM), SDDM-тема, desktop-база | `modules/desktop/plasma/`, `modules/desktop/sddm/`, `modules/desktop/default.nix` |
| AMD-графика, firmware | `modules/hardware/` |
| Ядро (`pkgs.unstable.linuxPackages_latest`) | `hosts/thinkpad/kernel.nix` |
| unstable-оверлей | `modules/unstable.nix` |
| Мелкие утилиты без настроек | `hosts/thinkpad/packages.nix` |

## Куда добавлять

| Хочу | Делаю |
|---|---|
| Программу с настройками | `modules/apps/<имя>.nix`, импорт в `hosts/thinkpad/default.nix` |
| Только HM-настройки | `modules/home/<имя>.nix`, импорт в `modules/home/user.nix` |
| Настройку этой машины | `hosts/thinkpad/<имя>.nix`, импорт в `hosts/thinkpad/default.nix` |
| Утилиту без настроек | `hosts/thinkpad/packages.nix` |
| Пакет из unstable | В `modules/unstable.nix`: поле в `unstable = {...}` + подмена `имя = final.unstable.имя`. Ядро — только через `pkgs.unstable.linuxPackages_latest`, глобальный `linuxPackages_latest` не подменять |
| Файл, который Plasma пишет сама | `modules/desktop/plasma/assets/` |

Исключения: `modules/home/sync.nix` лежит в `home/`, но это системный
модуль (импорт из `hosts/thinkpad/default.nix`); `modules/desktop/plasma/`
наоборот — пользовательский (импорт из `modules/home/user.nix`).
Вендорная копия (`apps/throne/upstream-module.nix`) правится только
синхронизацией с upstream, ручных правок в ней нет.

## Правила коммитов

- Рефакторинг и поведение — отдельными коммитами. Один перенос — один коммит.
- После каждого шага: `nix flake check`, сборка toplevel, `nvd diff`
  против прошлой сборки. У чистого рефакторинга diff пуст; не пуст — стоп.
- Дубли ищутся по `outPath`, не по имени. Совпал — рефакторинг,
  разошёлся — поведение отдельным коммитом.
- В комментариях только «почему» и только проверенное (`nix eval` /
  исходник nixpkgs). Непроверенное помечать «НЕ ПРОВЕРЕНО».
- Секретов в репо нет: пароли, ключи, токены живут в `/etc/shadow`,
  `~/.ssh`, `~/.config`.
- Запрещено: `nixos-rebuild switch/boot/test`, `sudo`. Только сборка и
  `nvd diff`, переключает владелец.
