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
    # linger — демон пользователя живёт и до входа в графическую сессию.
    # Нужен syncthing (modules/apps/syncthing.nix): синхронизация стартует сразу после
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
}