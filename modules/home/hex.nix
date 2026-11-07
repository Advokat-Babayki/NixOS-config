# Hex — локальный голосовой ввод (диктовка): удерживаешь сочетание,
# говоришь, текст вставляется под курсор. Модель распознавания живёт
# в ~/.local/share/hex и не попадает в Nix store; скачать её один раз:
#   hex model install
# Обновляется вместе с флейком (hex.input), а не самим приложением.

{ hexPackage, ... }:

{
  programs.hex = {
    # Пакет собирается в flake.nix: rustc из unstable, nixpkgs системный.
    package = hexPackage;
    enable = true;
    # Пользовательский systemd-юнит стартует вместе с графической сессией.
    autostart = true;
    settings = {
      # Терминал (kitty) вставляет по Ctrl+Shift+V; без этого Hex шлёт
      # Ctrl+V, и opencode, как и любой TUI, диктовку не получает.
      paste_with_shift = true;
    };
  };
}
