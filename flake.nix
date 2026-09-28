{
  description = "Modular NixOS configuration for ThinkPad (Ryzen 7 3700U / Vega Mobile)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    { self, nixpkgs, nixpkgs-unstable, home-manager, ... }:
    let
      system = "x86_64-linux";
      unstablePkgs = nixpkgs-unstable.legacyPackages.${system};
    in
    {
      nixosConfigurations.thinkpad = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./hosts/thinkpad
          home-manager.nixosModules.home-manager
        ];
        specialArgs = { inherit unstablePkgs; };
      };
    };
}
