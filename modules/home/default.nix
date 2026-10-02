# Подключение Home Manager.
#
# Home Manager владеет только пользовательскими файлами (~/.config/...).
# Системные настройки остаются в hosts/ и modules/ — так при смене
# домашней директории не ломается система.
#
# Учётная запись пользователя — в account.nix, домашний каталог и его
# импорты — в user.nix.

{
  lib,
  config,
  pkgs,
  unstablePkgs,
  ...
}:

{
  imports = [ ./account.nix ];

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