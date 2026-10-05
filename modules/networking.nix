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
  #
  # Карта здесь Realtek RTL8822BE (PCI 10ec:b822), драйвер rtw88_8822be.
  # На ней Wi-Fi рвался каждые 1-6 минут: NetworkManager писал
  #   device (wlp4s0): link timed out.
  #   Activation: failed for connection 'I use arch btw'
  # а ядро — association ... timed out и спам
  #   rtw88_8822be: failed to get tx report from firmware
  # Обрыв на L2, до DHCP. По USB-модему с телефона всё работает — там
  # Wi-Fi в деле не участвует, так что дело в карте, а не в роутере.
  #
  # Раньше та же болезнь была и на CachyOS (см. fish_history: правки
  # /etc/NetworkManager/conf.d/default-wifi-powersave-on.conf,
  # disable-random-mac.conf и /etc/modprobe.d/rtw88.conf в феврале 2026),
  # там в итоге поставили внешний драйвер rtw88-dkms-git.

  # Энергосбережение Wi-Fi выключено (2 = powersave off, 3 = on).
  # Дефолт NetworkManager — 3, то есть экономия была включена, и для
  # rtw88_8822be это прямой триггер отвалов. На CachyOS то же самое
  # делалось файлом default-wifi-powersave-on.conf.
  networking.networkmanager.wifi.powersave = false;

  # Рандомизация MAC при сканировании выключена. С ней rtw88_8822be
  # тоже теряет ассоциацию (на CachyOS был disable-random-mac.conf).
  networking.networkmanager.wifi.scanRandMacAddress = false;

  # Прошивка карты уходит в глубокий низкоэнергетичный режим и не
  # возвращается — отсюда "link timed out". Оба параметра по умолчанию N
  # (проверено в /sys/module/rtw88_*/parameters/).
  boot.extraModprobeConfig = ''
    options rtw88_core disable_lps_deep=1
    options rtw88_pci disable_aspm=1
  '';

  # Runtime PM для карты (power/control: auto -> on). Общий
  # powerManagement.enable = false отключил бы PM у ВСЕХ устройств
  # и заодно сон, поэтому точечное udev-правило на PCI-слот 04:00.0.
  services.udev.extraRules = ''
    ACTION=="bind", SUBSYSTEM=="pci", ATTR{address}=="0000:04:00.0", TEST=="power/control", ATTR{power/control}="on"
  '';

  # ---- Файрвол ----
  # Заменяет ufw из CachyOS. Открыты только порты, нужные службам
  # из hosts/thinkpad/services.nix (ssh 22, tailscale 41641).
  networking.firewall.enable = true;
  # 22 открывает services.openssh.openFirewall, 27036/27037 —
  # programs.steam с remotePlay.openFirewall. Явный список пуст.
  networking.firewall.allowedTCPPorts = [ ];
  networking.firewall.allowedUDPPorts = [ 41641 ]; # Tailscale
}
