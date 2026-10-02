# Структура репозитория

Модульный NixOS-конфиг. Одна машина: ThinkPad AdvokatThinkPad (x86_64-linux).

## Зоны

| Зона | Где | Что там |
|---|---|---|
| **Хост** | `hosts/thinkpad/` | Всё, что специфично для этой машины |
| **Модули** | `modules/` | Переиспользуемое: работает на любом хосте |
| **Пакеты** | `hosts/thinkpad/packages.nix`, `modules/home/packages.nix` | Зоны человека |

## Правило модуля

- Есть `assets/` или несколько файлов → директория с `default.nix`
- Один файл без assets → плоский файл: `modules/<name>.nix`

## Куда класть

| Хочу | Кладу в |
|---|---|
| Настройку, работающую на любом хосте | `modules/<name>.nix` |
| Настройку этой машины | `hosts/thinkpad/<name>.nix` |
| Системный пакет | `hosts/thinkpad/packages.nix` |
| Личный пакет | `modules/home/packages.nix` |
| Настройку в `~/.config` | `modules/home/<name>.nix` |
| Файл, который Plasma пишет сама | `modules/desktop/plasma/assets/` |

## Как добавить модуль

1. Создать файл или директорию в своей зоне.
2. Прописать импорт: `hosts/thinkpad/default.nix` — для системного,
   `modules/home/user.nix` — для пользовательского.
3. Проверить: `nix flake check`.

## Разделение системного и пользовательского

Системные настройки — в `hosts/` и `modules/`. Пользовательские файлы
(`~/.config`, `~/.local`) — под Home Manager в `modules/home/`. Так при смене
домашней директории не ломается система.

`modules/desktop/plasma/` — пользовательский модуль, импортируется из
`modules/home/user.nix`, хотя лежит в desktop: он про Plasma, а не про
систему.

## Перед коммитом

- `nix flake check` — оценка конфига.
- `nix build .#nixosConfigurations.thinkpad.config.system.build.toplevel` — сборка.
- drvPath меняется при любой правке конфига, сам по себе он ничего не
  доказывает. Для проверки переноса сравнивай содержимое store-путей,
  а не их хеши: store-пути меняются от того, что конфиг лежит в другом
  месте на диске.