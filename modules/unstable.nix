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
        unstable = {
          opencode = unstableFull.opencode;
          linuxPackages_latest = unstableFull.linuxPackages_latest;
        };
        opencode = final.unstable.opencode;
      })
  ];
}
