# opencode v2: готовая сборка разработчиков, закреплённая пином.
#
# Почему не из nixpkgs: там только v1 (рецепт под исходники v1).
# Почему готовая сборка, а не из исходников: v2 распространяется
# готовыми файлами. Проверено: файл из npm-пакета @opencode/cli-linux-x64
# запускается и печатает свою версию.
# Версия и хеш — в pin.json рядом; обновляются скриптом update-check.sh.
# Только x86_64-linux: пин под эту платформу (машина — ThinkPad x86_64).

{
  lib,
  stdenv,
  fetchurl,
  patchelf,
  makeWrapper,
  ripgrep,
  wayland,
  libxcb,
}:

let
  pin = builtins.fromJSON (builtins.readFile ./pin.json);
in
stdenv.mkDerivation (finalAttrs: {
  pname = "opencode";
  version = pin.version;

  src = fetchurl {
    url = "https://registry.npmjs.org/@opencode/cli-linux-x64/-/cli-linux-x64-${finalAttrs.version}.tgz";
    hash = pin.hash;
  };

  sourceRoot = "package";

  nativeBuildInputs = [
    patchelf
    makeWrapper
  ];

  # Готовый файл, собирать нечего; strip ломает такие файлы.
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/opencode $out/bin/opencode
    runHook postInstall
  '';

  postFixup = ''
    # В файле зашит загрузчик /lib64 — его нет в NixOS.
    patchelf --set-interpreter "$(cat $NIX_CC/nix-support/dynamic-linker)" $out/bin/opencode
    # Библиотеки для вотчера файлов и буфера обмена.
    # НЕ ПРОВЕРЕНО в рантайме (по разбору llm-agents.nix).
    patchelf --set-rpath "${lib.makeLibraryPath [
      stdenv.cc.cc.lib
      wayland
      libxcb
    ]}" $out/bin/opencode
    # ripgrep на PATH — так же делает рецепт v1 в nixpkgs.
    wrapProgram $out/bin/opencode \
      --prefix PATH : ${lib.makeBinPath [ ripgrep ]}
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    # Дома в песочнице может не быть: так же страхуется рецепт v1 в nixpkgs.
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"
    $out/bin/opencode --version | grep -q "${finalAttrs.version}"
  '';

  meta = with lib; {
    description = "OpenCode 2 CLI (готовая сборка разработчиков)";
    homepage = "https://github.com/anomalyco/opencode";
    license = licenses.mit;
    mainProgram = "opencode";
    platforms = [ "x86_64-linux" ];
  };
})
