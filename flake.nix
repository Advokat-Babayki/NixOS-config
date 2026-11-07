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
    in
    {
      nixosConfigurations.thinkpad = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./hosts/thinkpad
          home-manager.nixosModules.home-manager
          { home-manager.sharedModules = [ hex.homeManagerModules.hex ]; }
        ];
        specialArgs = { inherit nixpkgs-unstable; };
      };
    };
}
