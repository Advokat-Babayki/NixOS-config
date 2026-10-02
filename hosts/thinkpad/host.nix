# Идентификация и платформа хоста.
#
# Всё, что делает машину именно этой машиной: имя, hostId, платформа.
# Остальное (диски, службы, пакеты) живёт в соседних файлах.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  networking.hostName = "AdvokatThinkPad";

  nixpkgs.hostPlatform = "x86_64-linux";

  # ZFS требует hostId, иначе модуль падает с assertion "ZFS requires
  # networking.hostId to be set".
  #
  # ГРАБЛИ: hostid записывается в метку пула ZFS при его создании. Пул
  # zpcachyos создан установщиком CachyOS на ЭТОМ ЖЕ ноутбуке, поэтому
  # значение обязано совпасть с тем, что было тогда, — иначе zpool import
  # откажет: "the pool has a hostid which does not match the system hostid".
  # Берём первые 8 символов /etc/machine-id:
  #   ed6a6bb17ab5458a831ce05533751ce4 -> ed6a6bb1
  networking.hostId = "ed6a6bb1";

  # По умолчанию NixOS импортирует при загрузке ЛЮБОЙ найденный zfs-пул
  # (forceImportRoot = true). С 26.11 дефолт станет false, и нам это нужно
  # сейчас: старый пул CachyOS не должен подхватываться сам. Импортируем
  # только вручную и только read-only (см. hardware.nix).
  boot.zfs.forceImportRoot = false;
  boot.zfs.forceImportAll = false;

  # Фиксирует формат конфигов. Менять только при осознанной миграции.
  system.stateVersion = "26.05";
}