# Ядро.
#
# Параметры загрузки и модули initrd живут в hardware.nix рядом с дисками:
# они описывают одну и ту же загрузку. Здесь только ВЫБОР ядра.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # Ядро следует за стабильной веткой: pkgs.linuxPackages_latest — это
  # указатель linux_latest из 26.05 (сейчас 7.2). Обновляется вместе с веткой
  # при `nix flake update` и замирает после её EOL, без прыжков на мажорки
  # из unstable.
  boot.kernelPackages = pkgs.linuxPackages_latest;
}