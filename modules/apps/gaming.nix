# Игры: Steam, Lutris, GameMode (заменяет пакеты cachyos-gaming-*).
#
# В CachyOS ставились кэш-версии Proton, MangoHud и GameMode.
# В NixOS всё это есть в стабильной ветке, отдельные сборки не нужны.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- Steam ----
  # В nixpkgs 26.05 модуль programs.steam сам добавляет в окружение
  # 32-битные графические библиотеки (extraLibraries), поэтому
  # extraPackages здесь не нужен. Раньше конфиг вручную указывал
  # 32bit.pvulkan — в 26.05 такой атрибут удалён, сборка падала.
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
  };

  # ---- GameMode: автоматическая оптимизация CPU/GPU при запуске игры ----
  programs.gamemode.enable = true;

  # ---- nix-ld: запуск бинарников, собранных под обычный Linux ----
  # Prism Launcher скачивает готовую Джаву от Mojang, а игра при старте
  # распаковывает нативные библиотеки LWJGL. И то и другое собрано под
  # glibc с загрузчиком /lib64/ld-linux-x86-64.so.2, которого в NixOS нет:
  # без nix-ld они падают с кодом 127 (см. stub-ld). nix-ld подставляет
  # настоящий ld.so и набор библиотек из nixpkgs.
  programs.nix-ld = {
    enable = true;

    # LWJGL, GLFW и OpenAL подгружают X11, GL, шрифты и звук через dlopen.
    # Список дополняет библиотеки из модуля nixpkgs, а не заменяет их.
    #
    # wayland, libxkbcommon, libxcb, flite добавлены для скачанного
    # Horizon (Rust-клиент): winit грузит Wayland/X11 через dlopen
    # («The wayland library could not be loaded»), нативному narrator
    # нужен libflite.so.1.
    libraries = with pkgs; [
      libx11
      libxext
      libxcursor
      libxrandr
      libxi
      libxrender
      libxtst
      libxxf86vm
      libglvnd
      wayland
      libxkbcommon
      libxcb
      flite
      freetype
      fontconfig
      alsa-lib
      udev
    ];
  };

  # NIX_LD и NIX_LD_LIBRARY_PATH модуль nixpkgs сам кладёт в
  # environment.sessionVariables, а те попадают в /etc/pam/environment,
  # который читает pam_env в сессии Plasma — переменные видит всё,
  # запущенное из графической сессии, включая Prism Launcher.

  # ---- Lutris: запуск Windows-игр ----
  # В nixpkgs 26.05 нет модуля programs.lutris — только пакет lutris
  # в packages.nix. Менеджер префиксов работает сам по себе.

  # ---- MangoHud и Gamescope: оверлей FPS и вложенный запуск ----
  # Пакеты в packages.nix, конфигурация оверлея — в ~/.config/MangoHud
  # (управляется через Home Manager, см. modules/home).

  # ---- WINE ----
  # В NixOS WINE поставляется как переменная окружения WINE, а не пакет
  # в PATH, чтобы версия совпадала с Proton. Пакет wine в packages.nix
  # нужен для запуска winetricks и менеджеров префиксов.

  # ---- 32-битная поддержка Steam ----
  # Клиент Steam в nixpkgs уже содержит необходимую разрядность.
}
