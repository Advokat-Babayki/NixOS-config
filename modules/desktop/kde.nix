# Plasma 6: оформление и поведение рабочего стола, перенесённые с CachyOS.
#
# Файлы ~/.config/kde* Plasma ПИШЕТ сама (панели при перетаскивании, kwinrc
# при перемещении окон, kdeglobals при смене темы). Поэтому обычный
# xdg.configFile не годится: он делает симлинк в /nix/store, который
# доступен только на чтение, и Plasma падает с ошибкой при сохранении.
#
# Здесь поэтому используется home.activation: файлы копируются как обычные
# записываемые файлы, но ТОЛЬКО при первом применении или когда сам
# конфиг изменился в репозитории (сверка по хешу). Правки, сделанные
# руками в System Settings, при обычном nixos-rebuild не затираются.
#
# Темы (Aurorae, Look-and-feel) ставятся через home.file — они только
# читаются, симлинк тут уместен и не создаёт проблем.

{
  lib,
  config,
  pkgs,
  ...
}:

let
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

  # Метка версии конфигов. Берём store-путь derivation: он меняется
  # ровно тогда, когда меняется содержимое каталога. Правки, сделанные
  # руками в System Settings, при обычном nixos-rebuild не затираются —
  # пока не изменён сам конфиг в репозитории.
  configHash = plasmaConfigs.outPath;

  # ---- Тема окон Se7enAero (Aurorae) ----
  # Пакета в nixpkgs нет, поэтому своя derivation через fetchurl.
  # sha256 зафиксирован: если автор выложит другую версию, сборка упадёт
  # с понятным сообщением вместо молчаливой смены внешнего вида окон.
  # GPL-2.0+, автор LinLinXZA, 14 файлов, 46 КБ.
  se7enAero = pkgs.stdenvNoCC.mkDerivation {
    pname = "Se7enAero";
    version = "0.3";
    src = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/linlinxza/Windows-7-Full-Theme-KDE-Plasma-only-/master/Se7enAero.zip";
      hash = "sha256-kAqOI25IdY+KOirxYNTFe9vUznXkjDY+RyZRJpM/B+I=";
    };
    # stdenv сам не умеет распаковывать zip, unzip нужен в сборке.
    nativeBuildInputs = [ pkgs.unzip ];
    installPhase = ''
      # unpackPhase уже вошёл в каталог Se7enAero, поэтому копируем
      # содержимое текущего каталога, а не сам каталог.
      mkdir -p "$out/share/aurorae/themes/Se7enAero"
      cp -r . "$out/share/aurorae/themes/Se7enAero/"
      chmod -R u+w "$out"
    '';
  };

  # ---- Look-and-feel "Main" с CachyOS ----
  # Его contents/defaults и определяли вид системы: тёмные цвета
  # BreezeDark, иконки breeze-dark, стиль виджетов Breeze, курсор breeze.
  # Файл раскладки org.kde.plasma.desktop-layout.js НЕ переносим — в нём
  # только позиции иконок на рабочем столе CachyOS (старые .gguf, .zip,
  # скриншоты). Раскладка панелей задаётся plasma-org.kde.plasma.desktop-appletsrc.
  cachyosLookAndFeel = pkgs.runCommand "cachyos-look-and-feel-main" { } ''
    mkdir -p "$out/share/plasma/look-and-feel"
    cp -r ${./assets/cachyos-lnf/Main} "$out/share/plasma/look-and-feel/"
  '';
in
{
  # ---- Тема окон ----
  home.file.".local/share/aurorae/themes/Se7enAero".source = "${se7enAero}/share/aurorae/themes/Se7enAero";

  # ---- Global theme (цвета, иконки, стиль) ----
  home.file.".local/share/plasma/look-and-feel/Main".source = "${cachyosLookAndFeel}/share/plasma/look-and-feel/Main";

  # ---- Конфиги Plasma ----
  home.activation.installPlasmaConfigs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    target="$HOME/.config"
    marker="$target/.plasma-configs.hash"
    expected=${lib.escapeShellArg configHash}

    if [ ! -f "$marker" ] || [ "$(cat "$marker" 2>/dev/null)" != "$expected" ]; then
      mkdir -p "$target"
      for name in ${lib.escapeShellArgs managedConfigs}; do
        cp -f "${plasmaConfigs}/$name" "$target/$name"
        # Plasma пишет в эти файлы от пользователя; на всякий случай
        # снимаем бит исполнения, если он был у исходника.
        chmod u+rw "$target/$name"
      done
      echo "$expected" > "$marker"
      echo "Настроены Plasma-конфиги из репозитория (хеш обновлён)."
    else
      echo "Настройки Plasma уже совпадают с репозиторием, пропускаю."
    fi
  '';
}
