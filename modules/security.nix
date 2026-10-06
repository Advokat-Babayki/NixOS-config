# Безопасность: sudo, polkit.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- sudo для группы wheel ----
  security.sudo.enable = true;
  security.sudo.wheelNeedsPassword = true;

  # ---- polkit: графический запрос пароля для административных действий ----
  # Нужен Plasma для монтирования дисков, управления питанием, docker.
  security.polkit.enable = true;

  # ---- Ключи и пароли ----
  # Ничего секретного в репозитории нет и не будет: SSH-ключи, токены,
  # базы KeePass и cookies живут только в ~/.ssh и ~/.config.

  # ---- Файрвол ----
  # Настраивается в modules/networking.nix.

  # ---- SSH-сервер выключен ----
  # Клиент остаётся (пакет тянет programs.ssh через corePackages),
  # сервера и юнитов sshd нет.

  # ---- Проверка initrd ----
  # В NixOS 26.05 опция называется checkJournalingFS (не checkJournal).
  # Проверяет целостность ФС в initrd; на ноутбуке с шифрованием
  # осознанный компромисс — при подмене раздела диск всё равно
  # не расшифруется без пароля.
  boot.initrd.checkJournalingFS = false;
}
