# Plasma 6: оформление рабочего стола, перенесённое с CachyOS.
# Модуль пользовательский (Home Manager), импортируется из home/user.nix.
#
# Конфиги Plasma из assets/kde/ копируются в ~/.config ОДИН РАЗ, при первом
# входе: Plasma пишет в эти файлы постоянно, и симлинк в /nix/store (как у
# xdg.configFile) запись бы уронил. Дальше ~/.config принадлежит
# пользователю, rebuild настройки не затирает.
#
# Темы Plasma только читает, поэтому они ставятся декларативно через
# home.file — симлинк тут не мешает.
#
# Вернуть настройки CachyOS: удалить ~/.config/kde* и ~/.config/plasma-*.

{
  lib,
  config,
  pkgs,
  ...
}:

let
  # ЛОВУШКА NIX: внутри derivation путь ./assets/Theme становится store-путём,
  # и последний компонент у него — не "Theme", а "<хеш>-Theme". Поэтому
  # `cp -r ${./assets/Theme} dest/` даёт dest/<хеш>-Theme и Plasma не находит
  # тему. Правильно — копировать содержимое каталога через "/.".

  # Файлы, которые копируются в ~/.config. Порядок не важен.
  managedConfigs = [
    "kdeglobals"
    "kwinrc"
    "kglobalshortcutsrc"
    "plasmashellrc"
    "plasmarc"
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
  # Файлы лежат в assets/, а не качаются через fetchurl: нужной сборки нет
  # ни в nixpkgs, ни у автора на GitHub (там старая версия, у которой рамки
  # окон полностью прозрачные), а kde-look закрыт антиботом. assets/ — это
  # ровно те файлы, которые стояли на CachyOS. GPL-2.0+, автор LinLinXZA.
  se7enAero = pkgs.runCommand "Se7enAero" { } ''
    mkdir -p "$out/share/aurorae/themes/Se7enAero"
    cp -r ${./assets/aurorae-se7enaero}/. "$out/share/aurorae/themes/Se7enAero/"
  '';

  # ---- Look-and-feel "Main" с CachyOS ----
  # Его contents/defaults и определяли вид системы: тёмные цвета
  # BreezeDark, иконки breeze-dark, стиль виджетов Breeze, курсор breeze.
  # Раскладку рабочего стола org.kde.plasma.desktop-layout.js не переносим —
  # в ней только иконки со старой системы. Раскладку панелей задаёт
  # plasma-org.kde.plasma.desktop-appletsrc.
  cachyosLookAndFeel = pkgs.runCommand "cachyos-look-and-feel-main" { } ''
    mkdir -p "$out/share/plasma/look-and-feel"
    cp -r ${./assets/cachyos-lnf/Main}/. "$out/share/plasma/look-and-feel/Main/"
  '';

  # ---- Plasma-тема Se7enAeroStyle (Aero-оформление панелей и виджетов) ----
  # На CachyOS лежала неактивной (plasmaparc её не подключал). Ставим как
  # доступную, но не навязываем, иначе вид уедет от CachyOS.
  se7enAeroStyle = pkgs.runCommand "Se7enAeroStyle" { } ''
    mkdir -p "$out/share/plasma/desktoptheme"
    cp -r ${./assets/Se7enAeroStyle}/. "$out/share/plasma/desktoptheme/Se7enAeroStyle/"
  '';

  # ---- Global theme Se7enAero (полный Aero-набор) ----
  # Тоже лежала на CachyOS неактивной. Её contents/defaults задают
  # Win7OS/fusion/Win11, а в kdeglobals на CachyOS этих значений не было —
  # значит применялась Main (Breeze). Ставим как запасной вариант.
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
  # В отличие от остальных настроек Plasma, эта навязывается при каждой
  # сборке: уведомления не должны висеть на экране, пока не нажат крестик.
  #
  # Ключ живёт не в plasmashellrc, а в plasmanotifyrc — отдельный файл
  # сервера уведомлений Plasma 6 (в Plasma 5 он был частью plasmashellrc).
  #
  # ГРАБЛИ: единица — секунды, но Plasma держит нижний предел около 5 с
  # (проверено: при popupDuration=1 уведомление живёт дольше 3 с, но
  # исчезает к 6-й секунде). Поэтому фактическое время будет 5 с, а не
  # 1. Ровно в одну секунду уходят только уведомления, где таймаут
  # задаёт сам клиент, — например, голосовой ввод (modules/home/
  # speech-note.nix, там стоит --expire-time=1000).
  # Путь задаём явно: у скрипта активации Home Manager в PATH есть минимум,
  # и kwriteconfig6 в нём не найдётся — вызов кончился бы "command not found"
  # и уронил home-manager.service. Через getExe', потому что у пакета kconfig
  # нет meta.mainProgram и обычный getExe догадался бы до несуществующего
  # бинарника "kconfig".
  home.activation.plasmaNotificationTimeout = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${lib.getExe' pkgs.kdePackages.kconfig "kwriteconfig6"} --file "$HOME/.config/plasmanotifyrc" \
      --group General --key popupDuration 1
  '';

  # ---- Уведомление портала о «удалённом сеансе» ----
  # KDE на каждый восстановленный сеанс RemoteDesktop показывает попап
  # «Удалённо управляемый сеанс начат» (xdg-desktop-portal-kde,
  # событие remotedesktopstarted). Hex использует этот портал для вставки
  # текста на Wayland, поэтому попап вылезал после каждой диктовки.
  # Гасим попапы и историю только у этого сервиса: screencast-ошибки
  # портала тоже пропадут, других событий у него нет.
  #
  # ГРАБЛИ (проверено): plasmashell не перечитывает plasmanotifyrc на ходу —
  # запись через kwriteconfig6 --notify при живом демоне попап не убирает.
  # Настройка вступает в силу после перезапуска plasmashell, то есть при
  # следующем входе в сессию.
  home.activation.plasmaPortalNotifications = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${lib.getExe' pkgs.kdePackages.kconfig "kwriteconfig6"} --file "$HOME/.config/plasmanotifyrc" \
      --group Services --group xdg-desktop-portal-kde --key ShowPopups --type bool false
    ${lib.getExe' pkgs.kdePackages.kconfig "kwriteconfig6"} --file "$HOME/.config/plasmanotifyrc" \
      --group Services --group xdg-desktop-portal-kde --key ShowInHistory --type bool false
  '';
}
