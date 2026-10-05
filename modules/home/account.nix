# Пользователь advokat_babayki: учётная запись и группы.
#
# Пароль намеренно не задаётся в конфиге: он ставится один раз командой
# passwd и хранится в /etc/shadow, а не в репозитории.
#
# Домашний каталог пользователя (Home Manager) — в home/user.nix.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  users.users.advokat_babayki = {
    isNormalUser = true;
    uid = 1000;
    description = "advokat-Babayki";
    # fish в PATH, чтобы пользовательский промпт видел nix-каталоги.
    # Тот же пакет указан в packages.nix для системного PATH.
    shell = pkgs.fish;
    # linger — демон пользователя живёт и до входа в графическую сессию.
    # Нужен syncthing (home/sync.nix): синхронизация стартует сразу после
    # загрузки, а не после логина в Plasma.
    linger = true;
    # wheel — sudo; video/audio — устройства; networkmanager — сеть;
    # docker — контейнеры без sudo; dialout — serial для ESP.
    # adbusers нет: programs.adb удалён из nixpkgs, adb идёт через
    # uaccess (android-tools уже в системе).
    extraGroups = [
      "wheel"
      "networkmanager"
      "video"
      "audio"
      "docker"
      "dialout"
    ];
  };

  # fish и здесь, и в users.users.advokat_babayki.shell: defaultUserShell
  # задаёт оболочку всем новым пользователям и root, но проверка NixOS
  # требует, чтобы programs.fish был включён именно в системном модуле —
  # Home Manager тут не считается.
  users.defaultUserShell = pkgs.fish;
  programs.fish.enable = true;
}