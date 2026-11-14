# Horizon: лаунчер Minecraft: Java Edition 26.3, переписанной на Rust.
#
# В nixpkgs 26.05 пакета нет, поэтому берём готовый бинарник из релиза
# launcher@0.2.64. Своя сборка из исходников (их flake.nix) тянет
# buildFHSEnv с gcc и glibc.dev ради компиляции нативных модов — для
# лаунчера это лишние гигабайты.
#
# HORIZON_LAUNCHER_NO_SELF_UPDATE=1 обязателен: без него лаунчер пытается
# обновить себя записью в /nix/store, которая только для чтения.
#
# Обновление версии: поменять version и оба hash (nix store prefetch-file).
{
  lib,
  pkgs,
  ...
}:

let
  version = "0.2.64";

  # Иконка из того же тега, что и бинарник.
  icon = pkgs.fetchurl {
    name = "horizon.png";
    url = "https://raw.githubusercontent.com/horizon-rust/horizon/f4d8d62c31ec2b08046faded7bef1b476783f319/packaging/icons/hicolor/256x256/apps/horizon.png";
    hash = "sha256-p2IduQpBfY49w+uuHlvPqhQvsMHwnh9kaouu9OygZ3c=";
  };

  horizon = pkgs.stdenv.mkDerivation {
    pname = "horizon-launcher";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/horizon-rust/horizon/releases/download/launcher%40${version}/horizon-launcher-linux-x86_64.tar.gz";
      hash = "sha256-I84jHrE79CA+qZB2tUC5NZbH32cAXlQp7LuqJSRb7mc=";
    };
    sourceRoot = ".";

    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
      pkgs.copyDesktopItems
    ];
    buildInputs = [
      pkgs.libxkbcommon
      pkgs.libxcb
      pkgs.stdenv.cc.cc.lib
    ];
    # GL и Vulkan лаунчер подгружает через dlopen.
    runtimeDependencies = [
      pkgs.libGL
      pkgs.vulkan-loader
    ];

    desktopItems = [
      (pkgs.makeDesktopItem {
        name = "horizon-launcher";
        desktopName = "Horizon";
        genericName = "Game launcher";
        comment = "Install, prepare and play Horizon, Minecraft: Java Edition rewritten in Rust";
        exec = "horizon-launcher";
        icon = "horizon";
        categories = [ "Game" ];
        startupWMClass = "horizon-launcher";
      })
    ];

    installPhase = ''
      runHook preInstall
      install -Dm755 horizon-launcher $out/bin/horizon-launcher
      install -Dm444 ${icon} $out/share/icons/hicolor/256x256/apps/horizon.png
      wrapProgram $out/bin/horizon-launcher \
        --set HORIZON_LAUNCHER_NO_SELF_UPDATE 1
      runHook postInstall
    '';

    meta = {
      description = "Launcher for Horizon, Minecraft: Java Edition rewritten in Rust";
      homepage = "https://playhorizon.dev";
      license = lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
      mainProgram = "horizon-launcher";
    };
  };
in
{
  environment.systemPackages = [ horizon ];
}
