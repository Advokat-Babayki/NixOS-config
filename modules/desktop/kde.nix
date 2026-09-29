# Plasma 6: оформление и поведение рабочего стола, перенесённые с CachyOS.
#
# ДЕКЛАРАТИВНО ПОЛНОСТЬЮ: репозиторий — единственный источник истины.
# При каждом nixos-rebuild конфиги накладываются заново, поэтому перенос
# системы воспроизводим, а настройки не теряются. Всё, что меняется
# через System Settings, затирается следующим rebuild — правится
# в assets/kde/, а не в интерфейсе.
#
# Файлы ~/.config/kde* Plasma ПИШЕТ сама во время сессии (панель
# перетащили, тему сменили, окно переместили). Поэтому здесь копирование
# через home.activation, а не xdg.configFile: симлинк в /nix/store
# доступен только на чтение, и Plasma при записи падает с ошибкой.
# Результат тот же (состояние = репозиторий), но файлы остаются
# записываемыми, поэтому текущая сессия работает без сбоев.
#
# Темы (Aurorae, Look-and-feel, plasma-тема) ставятся через home.file:
# их Plasma только читает, симлинк тут уместен и не мешает.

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

  # ---- Конфиги Plasma: накладываются при КАЖДОМ rebuild ----
  # Репозиторий — единственный источник истины. Любая правка через System
  # Settings затирается следующим nixos-rebuild.
  #
  # Почему копирование, а не xdg.configFile (симлинк в /nix/store):
  # Plasma пишет в эти файлы прямо во время сессии (панель перетащили,
  # тему сменили, окно переместили). Через симлинк в store запись
  # падает — Plasma ругается или молча теряет настройки. Копия даёт тот
  # же гарантированный результат (состояние = репозиторий), но остаётся
  # записываемой, поэтому текущая сессия работает без ошибок.
  home.activation.installPlasmaConfigs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    target="$HOME/.config"
    mkdir -p "$target"
    for name in ${lib.escapeShellArgs managedConfigs}; do
      cp -f "${plasmaConfigs}/$name" "$target/$name"
      # Снимаем бит исполнения, если он был у исходника.
      chmod u+rw "$target/$name"
    done
    echo "Конфиги Plasma наложены из репозитория (${toString (builtins.length managedConfigs)} файлов)."
  '';
}
