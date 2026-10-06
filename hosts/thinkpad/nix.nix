# Настройки самого Nix.
#
# Флаги, лицензии и хардлинк store. Сборку и обновление флака (nix update,
# nvd, nix-update) настраивают модули, см. packages.nix.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  nixpkgs.config.allowUnfree = true;

  # В CachyOS (как и в Arch) дефолт — true, то есть Nix хардлинкает
  # одинаковые файлы в /nix/store. У одного и того же пакета повторяются
  # LICENSE, man-страницы и .so без изменений — после хардлинков они
  # занимают место ОДИН раз. На 7.5 ГБ RAM это даёт заметно больше
  # эффективного кэша страниц. Цена — трата CPU при записи, для ноутбука
  # незаметно.
  nix.settings.auto-optimise-store = true;

  # Сборка мусора: раз в неделю, поколения старше 14 дней.
  # Ручной `nix-collect-garbage` больше не нужен.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # /tmp в памяти: на SSD не пишем, на 7.5 ГБ RAM съедает 2 ГБ только
  # при активном build. Второй по размеру потребитель — /nix/store.
  boot.tmp.useTmpfs = true;
}