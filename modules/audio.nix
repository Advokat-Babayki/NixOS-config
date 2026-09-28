# Звук: PipeWire + WirePlumber (заменяет pulseaudio/pulse из CachyOS).
#
# Пользовательские сервисы wirepl из CachyOS не переносятся: в NixOS
# это часть системного модуля, пользователю ничего настраивать не нужно.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # ---- Права для realtime-приложений ----
  security.rtkit.enable = true;

  # ---- PipeWire ----
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true; # для 32-битных игр
    pulse.enable = true; # совместимость с софтом, умеющим только PulseAudio
    wireplumber.enable = true;
  };

  # ---- Громкость и выключатель ----
  # playerctl в packages.nix даёт playerkey, которым удобно вешать
  # XF86Audio* на кнопки ThinkPad.
}
