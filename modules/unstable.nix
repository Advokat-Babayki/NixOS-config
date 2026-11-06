# Источник пакетов из nixos-unstable.
#
# unstable импортируется один раз с allowUnfree: legacyPackages
# игнорирует nixpkgs.config.allowUnfree.

{
  lib,
  pkgs,
  nixpkgs-unstable,
  ...
}:

{
  nixpkgs.overlays = [
    (final: prev:
      let
        unstableFull = import nixpkgs-unstable {
          system = prev.stdenv.hostPlatform.system;
          config.allowUnfree = true;
        };
      in
      {
        throne = unstableFull.throne;
      })
  ];
}
