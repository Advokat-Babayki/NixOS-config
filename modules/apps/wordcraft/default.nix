# WordCraft: GUI-текстовый процессор (Rust, egui) и wordcraft-cli в одном
# пакете. Пакет — ./package.nix, собран из релизного бинаря апстрима.
#
# Отдельной опции модуля нет: настраивать в системе нечего, программа сама
# держит конфиг и логи в ~/.config/wordcraft. Поэтому только systemPackages.
# Ярлык, иконки и mime-типы приходят из share/ пакета и подхватываются
# штатными xdg-модулями NixOS.

{
  pkgs,
  ...
}:

{
  environment.systemPackages = [ (pkgs.callPackage ./package.nix { }) ];
}
