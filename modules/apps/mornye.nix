# Mornye (бывший SpotiFLAC Desktop): загрузчик и менеджер музыки.
#
# В nixpkgs пакета нет, официальный Linux-артефакт — AppImage.
# wrapType2 распаковывает его в FHS-окружение на этапе сборки, поэтому
# FUSE в рантайме не нужен. Иконка и .desktop лежат внутри AppImage:
# берём их из отдельной распаковки того же src (сборка кешируется).
#
# Обновление версии: поменять version и hash (nix store prefetch-file).
{
  lib,
  pkgs,
  ...
}:

let
  version = "5.5.1";

  src = pkgs.fetchurl {
    url = "https://github.com/mornyeapp/Mornye-Desktop/releases/download/v${version}/Mornye-v${version}-linux-x86_64.AppImage";
    hash = "sha256-FbmGfz7EYHLgyRQDmLmYIq72p0gcDFn6bWg3WHKozFk=";
  };

  extracted = pkgs.appimageTools.extractType2 {
    pname = "mornye";
    inherit version src;
  };
in
{
  environment.systemPackages = [
    (pkgs.appimageTools.wrapType2 {
      pname = "mornye";
      inherit version src;

      # Бандл не несёт libepoxy, а Flutter GTK-движок линкуется с ней.
      # gst-plugins-good — декодеры FLAC/MP3/WAV: без них GStreamer
      # не открывает файлы (GST_CORE_ERROR_MISSING_PLUGIN).
      extraPkgs = pkgs: [
        pkgs.libepoxy
        pkgs.gst_all_1.gst-plugins-good
      ];

      extraInstallCommands = ''
        install -Dm644 ${extracted}/usr/share/icons/hicolor/512x512/apps/com.zarz.mornye.png \
          $out/share/icons/hicolor/512x512/apps/com.zarz.mornye.png
        install -Dm644 ${extracted}/usr/share/applications/com.zarz.mornye.desktop \
          $out/share/applications/com.zarz.mornye.desktop
      '';

      meta = {
        description = "Music player, organizer and lossless FLAC downloader";
        homepage = "https://desktop.mornye.com";
        license = lib.licenses.lgpl3Only;
        platforms = [ "x86_64-linux" ];
        mainProgram = "mornye";
      };
    })
  ];
}
