# Сеть: NetworkManager (заменяет netctl из CachyOS) и файрвол.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- Управление сетью ----
  networking.networkmanager.enable = true;

  # ---- Wi-Fi ----
  # На ThinkPad модуль беспроводной связи определяется автоматически
  # (iwlwifi для Intel, amdgpu не относится к сети).

  # ---- Файрвол ----
  # Заменяет ufw из CachyOS. Открыты только порты, нужные службам
  # из hosts/thinkpad/services.nix (ssh 22, tailscale 41641).
  networking.firewall.enable = true;
  networking.firewall.allowedTCPPorts = [ 22 60000 60001 ]; # Steam Remote Play
  networking.firewall.allowedUDPPorts = [ 41641 ]; # Tailscale
}
