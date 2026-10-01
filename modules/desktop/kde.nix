# Plasma 6: оформление и поведение рабочего стола, перенесённые с CachyOS.
#
# Конфиги Plasma здесь ИМПЕРАТИВНЫЕ — сознательно, по решению владельца.
# Файлы из assets/kde/ копируются в ~/.config только ОДИН РАЗ, при
# первом входе в систему. Дальше ~/.config принадлежит Plasma и
# пользователю: настройки меняются через System Settings, nixos-rebuild
# их не трогает, и ничего не теряется при переносе или пересборке.
#
# Почему копирование, а не xdg.configFile (симлинк в /nix/store):
# Plasma пишет в эти файлы постоянно (панель перетащили, тему сменили,
# окно переместили). Через симлинк в store запись падает — Plasma
# ругается или молча теряет настройки. Обычный файл записывается
# свободно, поэтому System Settings работает как положено.
#
# Декларативная часть этого модуля — темы: Aurorae, Global theme и
# plasma-тема. Их Plasma только читает, поэтому home.file с симлинком
# тут уместен и не мешает менять настройки вручную.
#
# Чтобы вернуть исходные настройки CachyOS: удалить ~/.config/kde*,
# ~/.config/plasma-* и пересобрать систему.

{
  lib,
  config,
  pkgs,
  ...
}:

let
  # ВНИМАНИЕ, типичная ловушка Nix: внутри derivation путь ./assets/Theme
  # становится store-путём, и его последний компонент — не "Theme",
  # а "<хеш>-Theme". Поэтому `cp -r ${./assets/Theme} dest/` даёт
  # dest/<хеш>-Theme, и Plasma не находит тему. Правильно — копировать
  # СОДЕРЖИМОЕ каталога через "/." : `cp -r ${./assets/Theme}/. dest/Theme/`.

  # Файлы, которые копируются в ~/.config. Порядок не важен.
  managedConfigs = [
    "kdeglobals"
    "kwinrc"
    "kglobalshortcutsrc"
    "plasmashellrc"
    "plasma-org.kde.plasma.desktop-appletsrc"
    "plasmaparc"
    "plasmanotifyrc"
    "kscreenlockerrc"
    "kcminputrc"
    "kxkbrc"
  ];

  # Собираем каталог с конфигами в отдельный derivation: Home Manager
  # активирует файлы на живой системе уже после сборки, и исходники флака
  # к этому моменту могут быть удалены сборщиком мусора. Ссылка на
  # store-путь этого derivation переживает активацию.
  plasmaConfigs = pkgs.runCommand "plasma-configs" { } ''
    mkdir -p "$out"
    cp ${./assets/kde}/* "$out/"
  '';

  # ---- Тема окон Se7enAero (Aurorae) ----
  # Файлы лежат в assets/, а не качаются через fetchurl. Причина: нужной
  # сборки нет ни в nixpkgs, ни в репозитории автора на GitHub — там
  # лежит старая версия с decoration.svgz на 3.5 КБ вместо
  # decoration.svg на 217 КБ, из-за чего рамки окон были полностью
  # прозрачными. В kde-look за тему стоит антибот (Anubis), поэтому
  # автоматическая загрузка оттуда тоже ненадёжна. assets/ — это ровно
  # те файлы, которые стояли на CachyOS. GPL-2.0+, автор LinLinXZA.
  se7enAero = pkgs.runCommand "Se7enAero" { } ''
    mkdir -p "$out/share/aurorae/themes/Se7enAero"
    cp -r ${./assets/aurorae-se7enaero}/. "$out/share/aurorae/themes/Se7enAero/"
  '';

  # ---- Look-and-feel "Main" с CachyOS ----
  # Его contents/defaults и определяли вид системы: тёмные цвета
  # BreezeDark, иконки breeze-dark, стиль виджетов Breeze, курсор breeze.
  # Файл раскладки org.kde.plasma.desktop-layout.js НЕ переносим — в нём
  # только позиции иконок на рабочем столе CachyOS (старые .gguf, .zip,
  # скриншоты). Раскладка панелей задаётся plasma-org.kde.plasma.desktop-appletsrc.
  cachyosLookAndFeel = pkgs.runCommand "cachyos-look-and-feel-main" { } ''
    mkdir -p "$out/share/plasma/look-and-feel"
    cp -r ${./assets/cachyos-lnf/Main}/. "$out/share/plasma/look-and-feel/Main/"
  '';

  # ---- Plasma-тема Se7enAeroStyle (Aero-оформление панелей и виджетов) ----
  # На CachyOS лежала рядом, но plasmaparc её не подключал: активной была
  # Breeze. Ставим как доступную — переключается в System Settings ->
  # Глобальная тема. НЕ навязываем, иначе вид уедет от CachyOS.
  se7enAeroStyle = pkgs.runCommand "Se7enAeroStyle" { } ''
    mkdir -p "$out/share/plasma/desktoptheme"
    cp -r ${./assets/Se7enAeroStyle}/. "$out/share/plasma/desktoptheme/Se7enAeroStyle/"
  '';

  # ---- Global theme Se7enAero (полный Aero-набор) ----
  # Тоже лежала на CachyOS неактивной. Её contents/defaults задают
  # Win7OS/fusion/Win11 — а в kdeglobals на CachyOS этих значений не
  # было, значит применялась Main (Breeze). Ставим как запасной вариант.
  se7enAeroGlobal = pkgs.runCommand "Se7enAero-global" { } ''
    mkdir -p "$out/share/plasma/look-and-feel"
    cp -r ${./assets/Se7enAero}/. "$out/share/plasma/look-and-feel/Se7enAero/"
  '';
in
{
  # ---- Тема окон ----
  home.file.".local/share/aurorae/themes/Se7enAero".source = "${se7enAero}/share/aurorae/themes/Se7enAero";

  # ---- Global theme (цвета, иконки, стиль) ----
  home.file.".local/share/plasma/look-and-feel/Main".source = "${cachyosLookAndFeel}/share/plasma/look-and-feel/Main";

  # ---- Запасные темы: доступны, но не навязаны ----
  home.file.".local/share/plasma/desktoptheme/Se7enAeroStyle".source = "${se7enAeroStyle}/share/plasma/desktoptheme/Se7enAeroStyle";
  home.file.".local/share/plasma/look-and-feel/Se7enAero".source = "${se7enAeroGlobal}/share/plasma/look-and-feel/Se7enAero";

  # ---- Конфиги Plasma: разовая установка ----
  # Копируются только те файлы, которых ещё нет в ~/.config. Поэтому:
  #   * при первом входе на новой системе Plasma получает вид CachyOS;
  #   * дальше ~/.config принадлежит пользователю и Plasma — rebuild
  #     ничего не затирает, настройки живут своей жизнью;
  #   * если файл случайно удалить, он вернётся из репозитория.
  #
  # Флаг apply-once можно отключить удалением маркера, а вернуть
  # исходные настройки — удалением самих файлов и пересборкой.
  home.activation.installPlasmaConfigs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    target="$HOME/.config"
    mkdir -p "$target"
    copied=0
    for name in ${lib.escapeShellArgs managedConfigs}; do
      if [ ! -e "$target/$name" ]; then
        cp "${plasmaConfigs}/$name" "$target/$name"
        chmod u+rw "$target/$name"
        copied=$((copied + 1))
      fi
    done
    if [ "$copied" -gt 0 ]; then
      echo "Установлено конфигов Plasma с CachyOS: $copied (остальные не тронуты)."
    else
      echo "Конфиги Plasma уже на месте, ничего не изменено."
    fi
  '';

  # ---- Время показа уведомлений ----
  #
  # В отличие от остальных настроек Plasma, эта здесь навязывается при
  # каждой сборке: по запросу владельца уведомления не должны висеть на
  # экране, пока он не нажмёт крестик.
  #
  # Ключ живёт не в plasmashellrc, а в plasmanotifyrc — это отдельный
  # файл сервера уведомлений Plasma 6 (в Plasma 5 он был частью
  # plasmashellrc, и с тех пор путаница сохраняется). Проверено на
  # живой Plasma 6.6.6: после записи значения уведомление уходит само.
  #
  # ГРАБЛИ: единица — секунды, но Plasma держит нижний предел около 5 с
  # (проверено: при popupDuration=1 уведомление живёт дольше 3 с, но
  # исчезает к 6-й секунде). Поэтому фактическое время будет 5 с, а не
  # 1. Ровно в одну секунду уходят только уведомления, где таймаут
  # задаёт сам клиент, — например, голосовой ввод (modules/home/
  # voice-typing.nix, там стоит --expire-time=1000).
  # Путь задаём явно и именно к kwriteconfig6: у скрипта активации
  # Home Manager в PATH есть минимум, и kwriteconfig6 в нём не находится
  # — вызов кончится "command not found" и уронит home-manager.service.
  # Имя программы указываем через getExe', потому что у пакета kconfig
  # нет meta.mainProgram, и обычный getExe додумает бинарник "kconfig",
  # которого в пакете нет.
  home.activation.plasmaNotificationTimeout = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${lib.getExe' pkgs.kdePackages.kconfig "kwriteconfig6"} --file "$HOME/.config/plasmanotifyrc" \
      --group General --key popupDuration 1
  '';
}
