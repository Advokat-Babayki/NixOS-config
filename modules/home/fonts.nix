# Шрифты, которые нужны приложениям мимо fontconfig.
#
# WordCraft (модуль apps/wordcraft) ищет шрифты сам — в ~/.local/share/fonts,
# /usr/local/share/fonts и /usr/share/fonts (пути зашиты в бинарь), а
# fontconfig не читает. На NixOS /usr/share/fonts нет, поэтому шрифты,
# которые нужны .docx из вуза и офиса (Times New Roman, Calibri, Cambria),
# подкладываем симлинками сюда. Симлинки, а не копии: обновление пакета
# меняет путь в /nix/store, и ссылки переезжают вместе с ним.
{
  pkgs,
  ...
}:

{
  home.file.".local/share/fonts/corefonts".source =
    "${pkgs.corefonts}/share/fonts/truetype";
  home.file.".local/share/fonts/vista-fonts".source =
    "${pkgs.vista-fonts}/share/fonts/truetype";
}
