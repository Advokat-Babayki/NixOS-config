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
| git, vim, kitty, alacritty (HM) | `modules/home/{git,vim,kitty,alacritty}.nix` |
| opencode v2 (пин сборки + скрипт подтяжки + конфиг + плагины) | `modules/home/opencode/` |
| FreeDeepseekAPI (пин сборки + патчи + user-юнит) | `modules/apps/free-deepseek-api/` |
| llama.cpp (локальный сервер + local-llm) | `modules/apps/llama-cpp/default.nix` |
| syncthing (системный пакет + user-юнит) | `modules/apps/syncthing.nix` |
| Учётка, группы | `modules/home/account.nix` |
| openssh-клиент (сервер выключен, пакет через corePackages) | `programs.ssh` (модуль nixpkgs) |
| tailscale, docker, avahi, fstrim, ananicy-cpp, journald | `hosts/thinkpad/services.nix` |
| Вентилятор (`cooller` + `thinkpad_acpi`) | `hosts/thinkpad/cooller.nix` |
| tuned, upower | `hosts/thinkpad/tuned.nix` |
| zram, earlyoom, sysctl | `modules/memory.nix` |
| NetworkManager, файрвол, rtw88 | `modules/networking.nix` |
| sudo, polkit | `modules/security.nix` |
| PipeWire, rtkit | `modules/audio.nix` |
| Шрифты | `modules/fonts.nix` |
| Plasma (HM), SDDM-тема, desktop-база | `modules/desktop/plasma/`, `modules/desktop/sddm/`, `modules/desktop/default.nix` |
| Niri (вторая сессия, оболочка) | `modules/desktop/niri/default.nix` (система) + `modules/home/niri.nix` (HM) |
| AMD-графика, firmware | `modules/hardware/` |
| Ядро (`pkgs.linuxPackages_latest` из 26.05) | `hosts/thinkpad/kernel.nix` |
| Параметры ядра (митигации включены, `mitigations=off` убран) | `hosts/thinkpad/hardware.nix` |
| unstable-оверлей | `modules/unstable.nix` |
| Мелкие утилиты без настроек | `hosts/thinkpad/packages.nix` |

## Куда добавлять

| Хочу | Делаю |
|---|---|
| Программу с настройками | `modules/apps/<имя>.nix`, импорт в `hosts/thinkpad/default.nix` |
| Только HM-настройки | `modules/home/<имя>.nix`, импорт в `modules/home/user.nix` |
| Настройку этой машины | `hosts/thinkpad/<имя>.nix`, импорт в `hosts/thinkpad/default.nix` |
| Утилиту без настроек | `hosts/thinkpad/packages.nix` |
| Пакет из unstable | В `modules/unstable.nix`: подмена `имя = unstableFull.имя` |
| Файл, который Plasma пишет сама | `modules/desktop/plasma/assets/` |

Исключения: `modules/desktop/plasma/` — пользовательский модуль, хотя
лежит в desktop (импорт из `modules/home/user.nix`).
Вендорная копия (`apps/throne/upstream-module.nix`) — unstable-модуль
без одной строки (`security.polkit.enablePkexecWrapper`, её нет
в 26.05). Других ручных правок в ней нет. Удалить копию и вернуться
на штатный модуль, когда в стабильной ветке появится модуль Throne
с ThroneCore и без этой опции (после обновления релиза NixOS — сверить).

## Правила коммитов

- Рефакторинг и поведение — отдельными коммитами. Один перенос — один коммит.
- После каждого шага: `nix flake check`, сборка toplevel, `nvd diff`
  против прошлой сборки. «diff пуст» значит буквально
  `No version or selection state changes`. Не пуст — стоп.
- Дубли ищутся по `outPath`, не по имени. Совпал — рефакторинг,
  разошёлся — поведение отдельным коммитом.
- В комментариях только «почему» и только проверенное (`nix eval` /
  исходник nixpkgs). Непроверенное помечать «НЕ ПРОВЕРЕНО».
- Секретов в репо нет: пароли, ключи, токены живут в `/etc/shadow`,
  `~/.ssh`, `~/.config`.
- Запрещено: `nixos-rebuild switch/boot/test`, `sudo`. Только сборка и
  `nvd diff`, переключает владелец.
