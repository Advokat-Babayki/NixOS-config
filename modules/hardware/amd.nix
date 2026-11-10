# Графика: AMD Radeon Vega Mobile (Ryzen 7 3700U).
#
# В исходном конфиге CachyOS пришлось ставить ~70 пакетов lib32-* вручную.
# В NixOS это решается одной опцией hardware.graphics.enable32Bit — она
# тянет 32-битные библиотеки для Steam и Wine автоматически.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- Основная графика ----
  hardware.graphics = {
    enable = true;
    # 32-битная поддержка: Steam, Wine, старые игры.
    enable32Bit = true;
    # OpenCL для hashcat (перебор WPA-хешей на Vega 10).
    # clr — сам рантайм, clr.icd — описание ICD для загрузчика OpenCL.
    extraPackages = with pkgs; [
      rocmPackages.clr
      rocmPackages.clr.icd
    ];
  };

  # ---- Драйвер amdgpu ----
  # Модуль нужен в initrd, иначе при загрузке без графики не найдётся
  # и система упадёт в emergency shell.
  hardware.amdgpu.initrd.enable = true;

  # ---- Микрокод CPU ----
  # В nixpkgs 26.05 опция updateMicrocode стала булевой, а пакет
  # переименован: pkgs.amd-ucode больше не существует, микрокод лежит
  # в hardware.cpu.amd.microcodePackage (= pkgs.microcode-amd).
  hardware.cpu.amd.updateMicrocode = true;

  # ---- Firmware ----
  # Распространяемое ПО (bluetooth, wifi) нужно для ноутбука.
  hardware.enableRedistributableFirmware = true;
}
