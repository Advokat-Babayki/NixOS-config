# ЗОНА ЧЕЛОВЕКА №2: личные пакеты пользователя.
#
# Здесь только то, что нужно лично тебе, а не всей системе. Системные
# пакеты — в hosts/thinkpad/packages.nix.

{
  lib,
  config,
  pkgs,
  unstablePkgs,
  ...
}:

{
  home.packages = [
    # opencode берётся из nixpkgs-unstable: стабильная 26.05 отдаёт
    # 1.15.10, unstable — 1.18.31.
    unstablePkgs.opencode
  ];
}