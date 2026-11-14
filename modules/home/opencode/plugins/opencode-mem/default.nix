# opencode-mem: постоянная память для opencode (локальная векторная БД).
# Версия: npm-пакет opencode-mem, тарбайл закреплён хешем.
#
# Почему не сборка из исходников: v2-вход (dist/) уже собран в npm-тарбайле,
# а сборка из репозитория требует bun + tsc + сборку веб-морды. Здесь ставим
# только рантайм-зависимости, сам код берём готовым.
#
# Почему свой package-lock.json рядом: в апстриме npm-лока нет (там bun.lock),
# а buildNpmPackage работает только с npm-локом. Лок сгенерирован из
# package.json тарбайла. Регенерация при обновлении версии:
#   nix shell --impure --expr '(builtins.getFlake (toString /путь/к/NixOS-config)).inputs.nixpkgs.legacyPackages.x86_64-linux.nodejs' \
#     -c npm install --package-lock-only --ignore-scripts
# (в каталоге распакованного тарбайла с вырезанными devDependencies/scripts/files).
#
# Почему корневые index.js/tui.js свои: плагин, подключённый по пути,
# opencode грузит через <каталог>/index (package.json exports не читается —
# так описано в README плагина). Файлы повторяют одноимённые из репозитория
# плагина, чтобы реэкспорт шёл в dist/plugin.js и dist/tui.js.
#
# Почему в src вырезается поле files: npm pack в фазе установки кладёт в $out
# только перечисленное в files (в тарбайле — dist/ и package.json), поэтому
# без этого корневые index.js/tui.js в вывод бы не попали.
#
# Нативные зависимости (onnxruntime-node, @tursodatabase/database, @libsql/*)
# приходят готовыми бинарниками под linux-x64 — компиляции нет. Бинарники
# собраны не под Nix: без rpath onnxruntime_binding.node падал в рантайме на
# "libstdc++.so.6: cannot open shared object file" (виден в
# ~/.opencode-mem/opencode-mem.log), поэтому включён autoPatchelfHook с
# patchelfUnstable (см. nativeBuildInputs).
#
# Обновление версии: бамп version и hash (nix store prefetch-file на URL
# тарбайла) + регенерация лока + бамп npmDepsHash (lib.fakeHash -> сборка ->
# подставить got-значение).

{
  lib,
  stdenv,
  buildNpmPackage,
  fetchurl,
  runCommand,
  autoPatchelfHook,
  patchelfUnstable,
  jq,
}:

let
  version = "2.32.0";

  tarball = fetchurl {
    url = "https://registry.npmjs.org/opencode-mem/-/opencode-mem-${version}.tgz";
    hash = "sha256-F1hc6SxDk9OC5T/gI0cNksDAtnIqn22Rc5i0Pmedb04=";
  };
in
buildNpmPackage (finalAttrs: {
  pname = "opencode-mem";
  inherit version;

  # Правка rpath у ELF-бинарников из node_modules (см. комментарий выше).
  # patchelfUnstable (0.18) вместо штатного patchelf (0.15): последний при росте
  # .dynstr (длинный Nix-store RUNPATH) переносит .init/.plt в RW-сегмент у
  # libvips-cpp.so, собранной с -z separate-code, и сервер падает SIGSEGV при
  # dlopen (call_init). 0.18 корректно растит сегменты. Паттерн из nixpkgs
  # (firefox-bin, thunderbird-bin).
  # buildNpmPackage дополняет, а не затирает эти списки.
  nativeBuildInputs = [ autoPatchelfHook patchelfUnstable ];
  buildInputs = [ stdenv.cc.cc.lib ];

  src = runCommand "${finalAttrs.pname}-${finalAttrs.version}-src" {
    nativeBuildInputs = [ jq ];
  } ''
    mkdir -p $out
    tar xzf ${tarball} --strip-components=1 -C $out

    cp ${./package-lock.json} $out/package-lock.json
    cp ${./index.js} $out/index.js
    cp ${./tui.js} $out/tui.js

    # devDependencies и scripts не нужны: dist/ в тарбайле уже собран,
    # а npm ci в buildNpmPackage и так идёт с --ignore-scripts.
    jq 'del(.devDependencies, .scripts, .files)' $out/package.json > $out/package.json.tmp
    mv $out/package.json.tmp $out/package.json
  '';

  npmDepsHash = "sha256-xLa6ALWVMp+30sB4CgDD4PbSnIhekv3FbayrkhBnpOU=";

  # onnxruntime-node в postinstall тянет CUDA-библиотеки с nuget.org, а в
  # песочнице сети нет; CPU-бинарники для linux/x64 уже лежат в самом пакете
  # (bin/napi-v6/linux/x64). Переменная — документированный способ плагина
  # пропустить докачку (script/install.js, ONNXRUNTIME_NODE_INSTALL=skip).
  ONNXRUNTIME_NODE_INSTALL = "skip";

  # Сборка плагина (tsc + веб-морда) уже в тарбайле, шаг `npm run build` не нужен.
  dontNpmBuild = true;

  # Машина одна: x86_64-linux. Чужие бинарники onnxruntime (darwin/win32/
  # linux-arm64, ~250 МБ) в замыкании не нужны.
  #
  # Русская локаль веб-морды: апстрим ru не содержит, а словарь зашит в
  # минифицированный dist/web/assets/index-*.js. Скрипт вставляет перевод
  # по якорю en:{"tab-stats": (проверен в 2.32.0 и 2.42.0) — он не зависит
  # от хеша файла и имени минифицированной переменной. Ключи, добавленные
  # в будущих версиях, остаются английскими (штатный fallback апстрима);
  # пропавший якорь валит сборку, а не отдаёт молча полуанглийский UI.
  postInstall = ''
    rm -rf $out/lib/node_modules/opencode-mem/node_modules/onnxruntime-node/bin/napi-v6/darwin
    rm -rf $out/lib/node_modules/opencode-mem/node_modules/onnxruntime-node/bin/napi-v6/win32
    rm -rf $out/lib/node_modules/opencode-mem/node_modules/onnxruntime-node/bin/napi-v6/linux/arm64

    node ${./inject-ru.mjs} "$out/lib/node_modules/opencode-mem/dist/web" ${./ru.json}
  '';

  meta = with lib; {
    description = "OpenCode plugin: persistent memory with local vector database";
    homepage = "https://github.com/tickernelz/opencode-mem";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
  };
})
