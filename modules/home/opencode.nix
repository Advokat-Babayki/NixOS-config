# opencode: глобальные инструкции и конфиг.
#
# AGENTS.md — глобальный промпт opencode (TODO-дисциплина + стиль
# общения). Без него правила не действуют в других проектах: opencode
# читает ~/.config/opencode/AGENTS.md при старте в любом каталоге.
#
# Файл ставится через xdg.configFile, то есть симлинком в /nix/store.
# Промпт opencode только читает, поэтому это безопасно: правки удобнее
# вносить здесь, в assets/opencode/AGENTS.md, и делать rebuild.
#
# ВАЖНО: сам AGENTS.md запрещает упоминание этого образа в файлах репозитория,
# поэтому здесь только ссылка на файл, без цитат и пересказа.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  xdg.configFile."opencode/AGENTS.md".source = ./assets/opencode/AGENTS.md;

  # Пакет — здесь же: версия приходит из оверлея (modules/unstable.nix),
  # стабильная 26.05 отдаёт 1.15.10, unstable — 1.18.31.
  home.packages = [ pkgs.opencode ];
}
