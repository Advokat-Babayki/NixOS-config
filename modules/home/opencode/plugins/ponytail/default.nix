# ponytail: промпт-правила «ленивого сеньора» для opencode.
# Версия: npm-пакет @dietrichgebert/ponytail, тарбайл закреплён хешем.
#
# Почему не buildNpmPackage: у пакета нет ни одной npm-зависимости —
# только встроенные модули node (fs, os, path, url, child_process и т.д.).
# Поэтому достаточно распаковать тарбайл: дерево уже готово к запуску.
#
# Почему распаковка целиком, без выборочных файлов: пути внутри плагина
# относительные и считаются от его реального места. .opencode/plugins/
# ponytail.mjs требует ../../hooks/*.js и читает ../../skills и ../command.
# Вырезание любой ветки ломает команды или скиллы.
#
# Почему точка входа — каталог .opencode/plugins, а не файл: opencode v2
# принимает в plugins только каталог, а грузит из него index.js. В тарбайле
# index.js уже есть (реэкспорт ponytail.mjs), писать шим не нужно.
#
# Обновление версии: бамп version и hash (nix store prefetch-file на URL
# тарбайла).

{
  lib,
  runCommand,
  fetchurl,
}:

let
  version = "5.3.2";

  tarball = fetchurl {
    url = "https://registry.npmjs.org/@dietrichgebert/ponytail/-/ponytail-${version}.tgz";
    hash = "sha256-0ujvL5jo9wv0D/zT/xV2NP4TslcuEK1wpi/CbbbebcU=";
  };
in
runCommand "ponytail-${version}" {
  nativeBuildInputs = [ ];
  meta = with lib; {
    description = "OpenCode plugin: lazy senior dev ruleset (less code, fewer tokens)";
    homepage = "https://github.com/DietrichGebert/ponytail";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
  };
} ''
  mkdir -p $out
  tar xzf ${tarball} --strip-components=1 -C $out
''
