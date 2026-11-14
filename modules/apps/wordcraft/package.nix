# WordCraft: текстовый процессор на Rust (egui) плюс wordcraft-cli.
#
# В nixpkgs пакета нет, своего flake у апстрима тоже нет. Берём релизный
# tarball: внутри уже готовое FHS-дерево — bin (wordcraft, wordcraft-cli),
# .desktop, иконки hicolor, mime и metainfo, так что installPhase только
# копирует. Сборка из исходников не нужна: у апстрима свой CI, а проект
# тянет пять git-зависимостей из craft-libs на четырёх разных ревизиях.
#
# Обе программы линкуют только libc/libm/libgcc_s (проверено readelf -d).
# X11, Wayland, xkbcommon, Vulkan, EGL и dbus подгружаются через dlopen,
# поэтому живут в LD_LIBRARY_PATH обёртки, а не в buildInputs.
#
# Обновление: version и hash из SHA256SUMS.txt релиза на GitHub.
#   https://github.com/storytold/wordcraft/releases

{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  libx11,
  libxcb,
  libxcursor,
  libxi,
  libxkbcommon,
  wayland,
  vulkan-loader,
  libglvnd,
  dbus,
  espeak-ng,
}:

let
  # Имена взяты из `strings` по бинарю: libX11.so.6, libX11-xcb.so.1,
  # libXcursor.so.1, libXi.so.6, libxkbcommon.so.0, libxkbcommon-x11.so.0,
  # libwayland-client.so, libwayland-egl.so, libvulkan.so, libEGL.so.1,
  # libdbus-1.so.3.
  runtimeLibs = [
    libx11
    libxcb
    libxcursor
    libxi
    libxkbcommon
    wayland
    vulkan-loader
    libglvnd
    dbus
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "wordcraft";
  version = "0.18.1";

  src = fetchurl {
    url = "https://github.com/storytold/wordcraft/releases/download/v${finalAttrs.version}/wordcraft-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-MSoFfUbdgFl8EtzP0Ql84l7epAuqrrULy28BrBrrrbU=";
  };

  # Корень tarball — дерево без префикса usr/: bin/ и share/ сразу в нём.
  sourceRoot = "wordcraft-${finalAttrs.version}-linux-x86_64";

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [ stdenv.cc.cc.lib ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r bin share $out/
    runHook postInstall
  '';

  # Read Aloud озвучивает через espeak-ng (сам апстрим так и рекомендует).
  postFixup = ''
    wrapProgram $out/bin/wordcraft \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
      --suffix PATH : ${lib.makeBinPath [ espeak-ng ]}
  '';

  meta = {
    description = "Open-source word processor written in Rust";
    homepage = "https://getartcraft.com/apps/wordcraft";
    license = [
      lib.licenses.mit
      lib.licenses.asl20
    ];
    mainProgram = "wordcraft";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
