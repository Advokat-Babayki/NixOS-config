# opencode: глобальные инструкции и конфиг.
#
# AGENTS.md — глобальный промпт opencode (TODO-дисциплина + стиль
# общения). Без него правила не действуют в других проектах: opencode
# читает ~/.config/opencode/AGENTS.md при старте в любом каталоге.
#
# Файл ставится через xdg.configFile, то есть симлинком в /nix/store.
# Промпт opencode только читает, поэтому это безопасно: правки удобнее
# вносить здесь, в assets/AGENTS.md, и делать rebuild.
#
# ВАЖНО: сам AGENTS.md запрещает упоминание этого образа в файлах репозитория,
# поэтому здесь только ссылка на файл, без цитат и пересказа.

{
  lib,
  config,
  pkgs,
  ...
}:
let
  # v2 в nixpkgs нет (там только v1), поэтому готовая сборка
  # разработчиков с закреплённой версией (package.nix + pin.json).
  opencode-v2 = pkgs.callPackage ./package.nix { };
in
{
  xdg.configFile."opencode/AGENTS.md".source = ./assets/AGENTS.md;

  # Версии ставит nix, поэтому встроенные обновления выключены.
  xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    update = "disable";
    plugins = [ ];
  };

  # Пилот: локальные плагины грузятся сами из этой папки (схема v2).
  xdg.configFile."opencode/plugins/hello.js".source = ./assets/plugins/hello.js;

  home.packages = [ opencode-v2 ];
}
