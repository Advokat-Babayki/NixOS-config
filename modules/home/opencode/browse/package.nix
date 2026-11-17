# browse: серверная часть расширения Chrome (MCP-сервер `browse mcp`
# + relay на 127.0.0.1:19988). Расширение подключается к relay и водит
# вкладки через chrome.debugger; расширение ставится руками из Web Store,
# обновляется тоже само.
#
# Почему не из nixpkgs: пакета нет (проверено nix eval по локальному
# nixpkgs 26.05 — предлагает только browsh, это другое).
# Почему готовый бинарь, а не сборка из исходников: у апстрима свой CI,
# который релизит бинари; Проверено: бинарь из npm-пакета
# @opencode/browse-linux-x64 запускается и печатает свою версию.
# Зависимости только libc/libm/libpthread/libdl (проверено readelf -d),
# поэтому хватает patchelf --set-interpreter, без rpath и обёрток.
# Версия и хеш — в pin.json рядом; обновляются скриптом update-check.sh.
# Только x86_64-linux: пин под эту платформу (машина — ThinkPad x86_64).

{
  lib,
  stdenv,
  fetchurl,
  patchelf,
}:

let
  pin = builtins.fromJSON (builtins.readFile ./pin.json);
in
stdenv.mkDerivation (finalAttrs: {
  pname = "browse";
  version = pin.version;

  src = fetchurl {
    url = "https://registry.npmjs.org/@opencode/browse-linux-x64/-/browse-linux-x64-${finalAttrs.version}.tgz";
    hash = pin.hash;
  };

  sourceRoot = "package";

  nativeBuildInputs = [ patchelf ];

  # Готовый бинарь, собирать нечего.
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/browse $out/bin/browse
    runHook postInstall
  '';

  postFixup = ''
    # В файле зашит загрузчик /lib64 — его нет в NixOS.
    patchelf --set-interpreter "$(cat $NIX_CC/nix-support/dynamic-linker)" $out/bin/browse
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    # Дома в песочнице может не быть: так же страхуется рецепт opencode.
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"
    $out/bin/browse --version | grep -q "${finalAttrs.version}"
  '';

  meta = with lib; {
    description = "browse CLI: даёт агентам ваш настоящий браузер (MCP-сервер + relay)";
    homepage = "https://github.com/anomalyco/browse";
    license = licenses.mit;
    mainProgram = "browse";
    platforms = [ "x86_64-linux" ];
  };
})
