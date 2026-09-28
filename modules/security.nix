# Безопасность: sudo, polkit, SSH.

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

  # ---- Файрвол и SSH ----
  # Настраиваются в modules/networking.nix и hosts/thinkpad/services.nix.

  # ---- Запрет рут-доступа по SSH ----
  # Уже задано в services.nix: PermitRootLogin = "no".

  # ---- Проверка initrd ----
  # В NixOS 26.05 опция называется checkJournalingFS (не checkJournal).
  # Проверяет целостность ФС в initrd; на ноутбуке с шифрованием
  # осознанный компромисс — при подмене раздела диск всё равно
  # не расшифруется без пароля.
  boot.initrd.checkJournalingFS = false;
}
