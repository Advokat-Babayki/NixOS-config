{
  description = "Modular NixOS configuration for ThinkPad (Ryzen 7 3700U / Vega Mobile)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    # Локальный голосовой ввод Hex. Свой nixpkgs заменён нашим: иначе glibc
    # из unstable оказывается новее системных драйверов и Vulkan-окна нет.
    hex = {
      url = "github:anomalyco/hex";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, nixpkgs-unstable, home-manager, hex, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      # В nixpkgs 26.05 rustc 1.95, а hex требует 1.97 (crate oxc_*).
      # Компилятор берём из unstable, остальную сборку — из системного nixpkgs:
      # glibc должен совпадать с драйверами, иначе Vulkan-окно не открывается.
      hexPackage = hex.packages.${system}.default.override {
        rustPlatform = pkgs.makeRustPlatform {
          rustc = nixpkgs-unstable.legacyPackages.${system}.rustc;
          cargo = nixpkgs-unstable.legacyPackages.${system}.cargo;
        };
      };
    in
    {
      # Пусть flake check собирает hex, а не только оценивает конфиг.
      checks.${system}.hex = hexPackage;

      nixosConfigurations.thinkpad = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./hosts/thinkpad
          home-manager.nixosModules.home-manager
          {
            home-manager.sharedModules = [ hex.homeManagerModules.hex ];
            home-manager.extraSpecialArgs = { inherit hexPackage nixpkgs-unstable; };
          }
        ];
        specialArgs = { inherit nixpkgs-unstable; };
      };
    };
}
