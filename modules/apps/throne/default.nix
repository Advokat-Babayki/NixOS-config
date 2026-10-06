# Прокси и VPN: Throne — GUI-менеджер конфигураций на базе sing-box.
#
# Модуль — вендорная копия в ./upstream-module.nix, настройки — здесь.
#
# ГЛАВНОЕ: ставить только через programs.throne, и обязательно с
# tunMode.enable. Объяснение — почему это не косметика.
#
# TUN-режиму нужны привилегии (создать tun-интерфейс, рулить маршрутами).
# Обычно Throne просит их через pkexec/suid, но Nix store read-only:
# выставить suid на `share/throne/ThroneCore` физически невозможно. Поэтому
# патч nixpkgs `nixos-disable-setuid-request.patch` вообще убирает этот
# механизм и делает две вещи:
#   1) ищет `ThroneCore` в PATH (QStandardPaths::findExecutable) —
#      именно поэтому GUI целиком зависит от security.wrappers;
#   2) если не нашёл — показывает окно "Unable to elevate privileges
#      when installed with Nix".
#
# Модуль programs.throne при tunMode.enable создаёт
# /run/wrappers/bin/ThroneCore → ${package}/share/throne/ThroneCore
# с capabilities:
#   cap_net_admin,cap_net_raw,cap_net_bind_service,cap_sys_ptrace,cap_dac_read_search+ep
# Это ровно то, что проверяет `core-also-check-capabilities.patch`
# в ThroneCore, поэтому процесс поднимается не от root.
#
# ГРАБЛИ: если запустить /nix/store/...-throne/bin/throne напрямую,
# обёртки в PATH нет, core без capabilities — снова то же окно.
# Запускать только `throne` из systemPackages (или из меню приложений).
#
# Про polkit: правило против лишних запросов пароля к resolvectl внутри
# модуля не сработает — оно под условием services.resolved.enable, а у
# нас DNS раздаёт NetworkManager. Это не поломка: sing-tun в TUN-режиме
# раздаёт DNS сам.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  imports = [ ./upstream-module.nix ];

  programs.throne = {
    enable = true;

    tunMode.enable = true;

    # tunMode.setuid намеренно false (дефолт) — используются capabilities.
    # setuid работает, но процесс получает полного root без ограничений;
    # capabilities безопаснее и обычно достаточно.
  };
}
