# TEMPLATE hardware-configuration for the new 1TB SSD (sda, RUN S9).
# !!! ОБЯЗАТЕЛЬНО ЗАМЕНИТЬ !!!
# Загрузись в NixOS на втором диске и скопируй реальный файл:
#   cp /etc/nixos/hardware-configuration.nix ./hardware-configuration.nix
# Этот шаблон собран по blkid со стороны CachyOS и описывает ожидаемую
# разметку: EFI sda1 (vfat, UUID 35DD-6A9C), LUKS root sda2, LUKS swap sda3.
# Имена mapper-устройств (cryptroot / cryptswap) должны совпасть с тем,
# что задал установщик NixOS. Если имена другие — поправь ниже.

{ config, lib, pkgs, modulesPath, ... }:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  # LUKS-контейнеры (UUID сняты через blkid со стороны CachyOS, диск sda).
  boot.initrd.luks.devices."cryptroot".device = "/dev/disk/by-uuid/2043fc2a-bcd1-4e68-91e7-91dafdd8c823";
  boot.initrd.luks.devices."cryptswap".device = "/dev/disk/by-uuid/200ca7f1-92d6-4adf-9caa-405bae24314a";

  fileSystems."/" = {
    # После расшифровки cryptroot. Если установщик использовал другое имя
    # mapper-устройства или btrfs вместо ext4 — исправь здесь.
    device = "/dev/disk/by-uuid/REPLACE-WITH-UNLOCKED-ROOT-UUID";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/35DD-6A9C";
    fsType = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };

  swapDevices = [
    # { device = "/dev/disk/by-uuid/REPLACE-WITH-UNLOCKED-SWAP-UUID"; }
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # ThinkPad E595: AMD Ryzen 7 3700U (Picasso), сеть/звук через стандартные модули.
  boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "ahci" "usb_storage" "usbhid" "sd_mod" ];
  boot.kernelModules = [ "kvm-amd" ];
}
