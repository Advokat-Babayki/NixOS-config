# ThinkPad: точка входа. Только список импортов.
#
# Всё остальное разнесено по файлам:
#   host.nix       имя хоста, hostId, платформа, stateVersion
#   hardware.nix   диски, LUKS, btrfs, своп, загрузчик, параметры ядра
#   tuned.nix      профили питания
#   locale.nix     часовой пояс, локаль, раскладка
#   nix.nix        настройки Nix
#   packages.nix   environment.systemPackages
#   services.nix   фоновые службы
#
# ../../modules/ — переиспользуемые модули. Всё, что работает на любом
# хосте, живёт там; здесь — только то, что специфично для этой машины.
# Новый модуль: создать файл, добавить его в этот список.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  imports = [
    ./host.nix
    ./hardware.nix
    ./tuned.nix
    ./locale.nix
    ./nix.nix
    ./kernel.nix
    ./packages.nix
    ./services.nix
    ./cooller.nix
    ./amdgpu.nix
    ./ryzenadj.nix

    ../../modules/desktop
    ../../modules/desktop/sddm
    ../../modules/hardware
    ../../modules/unstable.nix
    ../../modules/audio.nix
    ../../modules/memory.nix
    ../../modules/networking.nix
    ../../modules/apps/throne
    ../../modules/security.nix
    ../../modules/apps/gaming.nix
    ../../modules/apps/horizon.nix
    ../../modules/apps/fish.nix
    ../../modules/apps/syncthing.nix
    ../../modules/apps/free-deepseek-api
    ../../modules/apps/llama-cpp
    ../../modules/apps/wordcraft
    ../../modules/fonts.nix
    ../../modules/home
  ];
}