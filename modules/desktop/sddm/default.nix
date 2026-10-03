# Экран входа (greeter SDDM): своя тема Breeze с обоями пользователя.
# Модуль системный, импортируется из hosts/thinkpad/default.nix.
#
# ПОЧЕМУ НЕ ТАК, КАК ХОЧЕТСЯ: в Plasma 6 нет гайки для фона greeter'а.
# KCM «Экран входа» умеет только выбрать тему SDDM, а фон берётся из
# theme.conf внутри самой темы. Стоковая тема breeze лежит в /nix/store,
# который read-only, и в её theme.conf жёстко прописан KDE Next:
#   background=/nix/store/…-breeze-6.6.6/share/wallpapers/Next/contents/images/5120x2880.png
# Поэтому SDDM на экране входа всегда показывал Next, а рабочий стол и
# блокировку — dot-hands.jpg. Расхождение было ровно в этом.
#
# РЕШЕНИЕ: копия темы breeze, в которой background поменян на нашу
# картинку. Логику и QML не трогаем — меняется только картинка.
#
# Почему картинка лежит в assets/, а не ссылается на ~/NAS/Zatviel/…:
#   * sddm-greeter поднимает демон sddm из display-manager.service, то
#     есть процесс идёт от root, и 0700 на домашней директории не помеха;
#   * но картинка в store гарантированно на месте к моменту старта
#     greeter'а и не зависит от того, смонтирован ли NAS;
#   * theme.conf существование файла не проверяет: если путь протухнет,
#     фон молча пропадёт. Со store-патчем такой класс ошибок исчезает.
# Цена — сменить обои greeter'а можно только пересборкой.

{
  lib,
  config,
  pkgs,
  ...
}:

let
  # Обои greeter'а. В store попадает самим телом derivation'а.
  wallpaper = ./assets/dot-hands.jpg;

  # Стоковая тема Plasma 6 — источник QML-логики и темы оформления.
  breeze = "${pkgs.kdePackages.plasma-desktop}/share/sddm/themes/breeze";

  # ЛОВУШКА NIX (та же, что в modules/desktop/plasma): внутри derivation
  # путь ./breeze становится store-путём, и последний компонент у него —
  # не "breeze", а "<хеш>-breeze". Поэтому `cp -r ${breeze} dest/` даст
  # dest/<хеш>-breeze, а SDDM ищет каталог по имени темы. Правильно —
  # копировать содержимое каталога через "/.".
  greeterTheme = pkgs.runCommand "sddm-theme-breeze-custom" { } ''
    mkdir -p "$out/share/sddm/themes"
    cp -r ${breeze}/. "$out/share/sddm/themes/breeze-custom/"
    chmod -R u+w "$out/share/sddm/themes/breeze-custom"
    sed -i \
      -e 's|^background=.*|background=${wallpaper}|' \
      -e 's|^type=.*|type=image|' \
      "$out/share/sddm/themes/breeze-custom/theme.conf"
    # Превью в KCM «Экран входа» осталось от breeze. На сам greeter
    # оно не влияет, но показывать чужую картинку в списке тем нечестно.
    # Имя оставляем .jpg — обманывать расширение незачем, Qt читает
    # картинку по содержимому, а не по суффиксу.
    rm -f "$out/share/sddm/themes/breeze-custom/preview.png"
    cp ${wallpaper} "$out/share/sddm/themes/breeze-custom/preview.jpg"
    sed -i 's|^Screenshot=.*|Screenshot=preview.jpg|' \
      "$out/share/sddm/themes/breeze-custom/metadata.desktop"
    # Оригинал theme.conf, из которого nixpkgs делал свой. Не читается,
    # но в нём лежит KDE Next — чтобы никто не принял его за рабочий.
    rm -f "$out/share/sddm/themes/breeze-custom/theme.conf.cmake.orig"
  '';
in
{
  services.displayManager.sddm = {
    # NixOS пишет это в [Theme] Current. SDDM принимает там абсолютный
    # путь как имя темы (src/daemon/Display.cpp, findGreeterTheme:
    # QDir::exists() для абсолютного пути истинен, absoluteFilePath
    # возвращает его без изменений) — поэтому ThemeDir менять не нужно.
    theme = "${greeterTheme}/share/sddm/themes/breeze-custom";

    # ГРАБЛИ: модуль NixOS дописывает курсор в [Theme] только когда
    # theme == "breeze". С переименованием этой проверки CursorTheme и
    # CursorSize исчезнут из sddm.conf, поэтому возвращаем их вручную —
    # с теми же значениями, что и у стоковой темы.
    settings.Theme = {
      CursorTheme = "breeze_cursors";
      CursorSize = 24;
    };
  };
}