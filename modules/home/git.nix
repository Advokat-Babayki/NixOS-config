# Git: личность и настройки поведения.
#
# Имя и почта в NixOS-конфиге нужны для коммитов конфигурации самой
# системы. Убери строки initialBranch/defaultBranch, если не нужны.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  programs.git = {
    enable = true;

    # В Home Manager опции userName/userEmail/aliases переименованы
    # в settings.* (26.05). Старые имена дают предупреждение при сборке.
    settings = {
      user = {
        name = "Advokat-Babayki";
        email = "hdp58804@gmail.com";
      };
      init.defaultBranch = "main";
      # Не засорять репозиторий хвостами при переносе строк.
      core.autocrlf = "input";
      # Подсветка изменений при git diff.
      color.diff = "always";
      # Русский вывод коммитов не нужен — оставляем английский.
      i18n.commitEncoding = "utf-8";
      # Не подсказывать переименования файлов при mv.
      status.renames = true;
      # Показывать коммит целиком, а не только заголовок.
      log.decorate = "auto";
      # Быстрый вывод графа веток.
      column.ui = "auto";

      alias = {
        st = "status --short --branch";
        lg = "log --oneline --graph --decorate --all";
        amend = "commit --amend --no-edit";
        unstage = "restore --staged";
        # Частая операция: интерактивное добавление с hunk-выбором.
        addp = "add --patch";
      };
    };
  };
}
