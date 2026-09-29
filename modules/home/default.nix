# Пользователь и Home Manager.
#
# Home Manager владеет только пользовательскими файлами (~/.config/...).
# Системные настройки остаются в hosts/ и modules/ — так при смене
# домашней директории не ломается система.
#
# Пользователь advokat_babayki (uid 1000) создаётся здесь же.
# Пароль не задаётся в конфиге намеренно: он ставится один раз
# командой passwd и хранится в /etc/shadow, а не в репозитории.

{
  lib,
  config,
  pkgs,
  unstablePkgs,
  ...
}:

{
  # ---- Пользователь ----
  users.users.advokat_babayki = {
    isNormalUser = true;
    uid = 1000;
    description = "advokat-Babayki";
    # fish в PATH, чтобы пользовательский промпт видел nix-каталоги.
    # Тот же пакет указан в packages.nix для системного PATH.
    shell = pkgs.fish;
    # linger — демон пользователя живёт и до входа в графическую сессию.
    # Нужен syncthing (modules/home/sync.nix): синхронизация стартует
    # сразу после загрузки, а не после логина в Plasma.
    linger = true;
    # wheel — sudo; video/audio — доступ к устройствам; storage — mount
    # без polkit-запросов; adbusers — adb для работы с телефоном.
    # zfs — доступ к импортированным пулам ZFS без polkit/sudo.
    extraGroups = [
      "wheel"
      "networkmanager"
      "video"
      "audio"
      "storage"
      "docker"
      "adbusers"
      "zfs"
    ];
  };

  # ---- Оболочка по умолчанию ----
  # Указываем fish и здесь, и в users.users.advokat_babayki.shell:
  # defaultUserShell задаёт оболочку всем новым пользователям и root,
  # но проверка NixOS требует, чтобы programs.fish был включён именно
  # в системном модуле (Home Manager тут не считается).
  users.defaultUserShell = pkgs.fish;
  programs.fish.enable = true;

  # ---- Home Manager ----
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    # Не перезаписывать существующие файлы молча: при конфликте Nix
    # оставит файл с суффиксом .hm-backup.
    backupFileExtension = "hm-backup";
    extraSpecialArgs = { inherit unstablePkgs; };
    users.advokat_babayki = import ./user.nix;
  };
}
