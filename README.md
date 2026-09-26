# NixOS ThinkPad — монолитный flake (переезд с CachyOS)

Вся конфигурация лежит в одном файле `configuration.nix`:
системные настройки (KDE Plasma 6, PipeWire, AMD Ryzen 7 3700U / Vega Mobile,
сеть, пользователь) + блок `home-manager.users` с дотфайлами (fish, kitty,
alacritty, niri) и git-настройками.

Состав репозитория:

```text
flake.nix                  # точка входа: nixpkgs 26.05 + home-manager
configuration.nix          # ВСЯ конфигурация (монолит)
hardware-configuration.nix # РЕАЛЬНЫЙ файл от установщика NixOS (btrfs + LUKS)
audit/                     # слепки аудита CachyOS: пакеты, службы
README.md                  # эта инструкция
```

Приватные данные в репозитории ОТСУТСТВУЮТ: нет SSH-ключей, GPG,
KeePass-баз, токенов, паролей, кук и history. `proxy.fish` (ссылка на
KeePass-файл) сознательно не перенесен.

## 0. Что нужно

- Установленная NixOS на втором диске (уже сделано), доступ в интернет.
- Этот репозиторий склонирован на машину с NixOS.
- `hardware-configuration.nix`, сгенерированный установщиком NixOS.

## 1. Установка git на свежей NixOS (если его нет)

```bash
nix-env -iA nixos.git
```

Проверка:

```bash
git --version
```

## 2. Клонирование репозитория

```bash
cd ~
git clone git@github.com:Advokat-Babayki/nixos-thinkpad.git
cd nixos-thinkpad
```

Если SSH-ключ еще не настроен на новой системе, через HTTPS:

```bash
git clone https://github.com/Advokat-Babayki/nixos-thinkpad.git
cd nixos-thinkpad
```

## 3. Проверка hardware-configuration.nix

Файл в репозитории — РЕАЛЬНЫЙ, от установщика NixOS: корень btrfs на
LUKS (`luks-2043fc2a-...`, сабволюмы `/`, `/home`, `/nix`), EFI sda1,
swap sda3. Перед первым запуском сверь с системой:

```bash
diff ./hardware-configuration.nix /etc/nixos/hardware-configuration.nix && echo "железо совпадает"
```

Если файлы разошлись (переустановка, другая разметка) — скопируй свежий:

```bash
cp /etc/nixos/hardware-configuration.nix ./hardware-configuration.nix
```

CachyOS-диск (nvme, пул `zpcachyos`) не трогаем — он остается запасным.

## 4. Проверка и первый запуск

Проверка без применения изменений:

```bash
sudo nixos-rebuild dry-build --flake .#thinkpad
```

Первый запуск:

```bash
sudo nixos-rebuild switch --flake .#thinkpad
```

После успешной сборки перезагрузись и выбери NixOS в загрузчике.
Ожидается: SDDM → KDE Plasma 6 (Wayland), shell fish, пользователь
`advokat_babayki`, hostname `AdvokatThinkPad` (flake-цель при этом
остается `.#thinkpad`).

## 5. Обновление пакетов и применение изменений

Обновить входы flake (версии nixpkgs / home-manager):

```bash
nix flake update
```

Применить изменения после правок `configuration.nix`:

```bash
sudo nixos-rebuild switch --flake .#thinkpad
```

## 6. Откат на предыдущее поколение

Если новая конфигурация сломала загрузку или сессию:

```bash
sudo nixos-rebuild switch --rollback
```

Затем перезагрузка. Старые поколения также доступны в меню
systemd-boot при старте.

## 7. Перенос данных со старой системы

Корневая ФС NixOS — LUKS/ext4, пул CachyOS `zpcachyos` не импортируется
автоматически. Для копирования `/home` вручную:

```bash
sudo zpool import -o readonly=on -R /mnt/old zpcachyos
ls /mnt/old/ROOT/cos/home/
sudo rsync -aHAX /mnt/old/ROOT/cos/home/advokat_babayki/ /home/advokat_babayki/
sudo zpool export zpcachyos
```

UID обеих систем `1000`, права сохранятся. НЕ копируй `~/.ssh`,
`~/.gnupg`, KeePass-базы и куки браузеров через общие носители —
перенеси их отдельно вручную.

## 8. Известные ручные шаги

- AUR-пакеты без аналогов в nixpkgs ставятся вручную
  (flatpak / AppImage): `deepseek-harness-bin`, `hytale-launcher-bin`,
  `koala-clash`, `throne-bin`, `pacextractor-git`.
- `tailscale up` требует интерактивной авторизации — выполняется вручную.
- Wi-Fi соединения NetworkManager и flatpak-приложения (`flatpak list`
  в `audit/`) переносятся вручную при необходимости.
- Если сборка упадет на имени пакета (например `ananicy`,
  `coolercontrol`, `claude-code`, `opencode`), закомментируй строку в
  `environment.systemPackages` и сообщи — подберем точное имя атрибута.
- Сессия niri доступна рядом с Plasma (пакет `niri` + конфиг уже в
  home-manager). Waybar в CachyOS не использовался (панель — noctalia
  под Plasma), отдельный конфиг waybar не переносился.
