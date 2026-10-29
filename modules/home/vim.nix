# vim: подсветка синтаксиса и базовые настройки для кода.
#
# Пакет vim ставится системно (hosts/thinkpad/packages.nix), но без
# ~/.vimrc он запускается в compatible-режиме и не включает syntax.
# Home Manager собирает vim с готовым vimrc через programs.vim.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  programs.vim = {
    enable = true;

    extraConfig = ''
      " Подсветка синтаксиса по типу файла (.c -> C, .nix -> Nix и т.д.)
      syntax on
      filetype plugin indent on

      " Отступы: 4 пробела, как принято в C
      set expandtab
      set tabstop=4
      set shiftwidth=4
      set autoindent

      " Номера строк и текущая позиция
      set number
      set ruler

      " Поиск
      set ignorecase
      set smartcase
      set incsearch

      " Не мусорить swap-файлами рядом с исходниками
      set noswapfile
    '';
  };
}
