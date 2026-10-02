# Локаль, часовой пояс, раскладка.
#
# i18n.* — системные опции NixOS, а не home.locale (его у Home Manager нет).
# LC_* выставлены все, а не только LC_TIME: fish подставляет их в промпт.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  time.timeZone = "Europe/Saratov";

  i18n.defaultLocale = "ru_RU.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "ru_RU.UTF-8";
    LC_COLLATE = "ru_RU.UTF-8";
    LC_CTYPE = "ru_RU.UTF-8";
    LC_IDENTIFICATION = "ru_RU.UTF-8";
    LC_MEASUREMENT = "ru_RU.UTF-8";
    LC_MONETARY = "ru_RU.UTF-8";
    LC_NAME = "ru_RU.UTF-8";
    LC_NUMERIC = "ru_RU.UTF-8";
    LC_PAPER = "ru_RU.UTF-8";
    LC_TELEPHONE = "ru_RU.UTF-8";
    LC_TIME = "ru_RU.UTF-8";
  };

  console.keyMap = "us";
}