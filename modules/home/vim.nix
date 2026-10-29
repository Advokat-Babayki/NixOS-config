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
  # Палитра взята из kitty.nix и fish.nix (Retro Cyberpunk).
  home.file.".vim/colors/cyberpunk.vim".text = ''
    " Cyberpunk 80s: неоново-фиолетовая палитра из конфигов kitty/fish.

    set background=dark
    hi clear
    if exists("syntax_on")
      syntax reset
    endif
    let g:colors_name = "cyberpunk"

    " --- Интерфейс ---
    hi Normal        guifg=#ffffff guibg=#241b2f
    hi Cursor        guifg=#241b2f guibg=#ff7edb
    hi CursorLine    guibg=#2e2440
    hi CursorLineNr  guifg=#ff7edb guibg=#2e2440 gui=bold
    hi LineNr        guifg=#5c4f73 guibg=#241b2f
    hi NonText       guifg=#493f5e
    hi SpecialKey    guifg=#5c4f73
    hi Visual        guibg=#493f5e
    hi Search        guifg=#241b2f guibg=#ff7edb
    hi IncSearch     guifg=#241b2f guibg=#03edf9
    hi MatchParen    guifg=#fede5d guibg=#493f5e gui=bold
    hi StatusLine    guifg=#9dffff guibg=#3a2e4d
    hi StatusLineNC  guifg=#6d5f85 guibg=#2e2440
    hi VertSplit     guifg=#493f5e guibg=#241b2f
    hi Pmenu         guifg=#ffffff guibg=#2e2440
    hi PmenuSel      guifg=#241b2f guibg=#ff7edb gui=bold
    hi PmenuSbar     guibg=#2e2440
    hi PmenuThumb    guibg=#ff7edb
    hi TabLine       guifg=#9dffff guibg=#2e2440
    hi TabLineFill   guibg=#241b2f
    hi TabLineSel    guifg=#ff7edb guibg=#241b2f gui=bold
    hi Folded        guifg=#6d5f85 guibg=#2e2440
    hi SignColumn    guibg=#241b2f
    hi ColorColumn   guibg=#2e2440

    " --- Сообщения ---
    hi ErrorMsg      guifg=#fe4450 guibg=#241b2f gui=bold
    hi WarningMsg    guifg=#fede5d
    hi ModeMsg       guifg=#72f1b8
    hi MoreMsg       guifg=#72f1b8
    hi Question      guifg=#72f1b8
    hi Directory     guifg=#03edf9
    hi Title         guifg=#ff7edb gui=bold
    hi Todo          guifg=#241b2f guibg=#fede5d gui=bold
    hi Error         guifg=#fe4450 gui=bold
    hi Underlined    guifg=#03edf9 gui=underline

    " --- Синтаксис ---
    hi Comment       guifg=#6d5f85 gui=italic
    hi Constant      guifg=#ff7edb
    hi String        guifg=#72f1b8
    hi Character     guifg=#72f1b8
    hi Number        guifg=#ff7edb
    hi Float         guifg=#ff7edb
    hi Boolean       guifg=#ff7edb
    hi Identifier    guifg=#ffffff
    hi Function      guifg=#03edf9 gui=bold
    hi Statement     guifg=#ff7edb gui=bold
    hi Conditional   guifg=#ff7edb gui=bold
    hi Repeat        guifg=#ff7edb gui=bold
    hi Label         guifg=#ff7edb gui=bold
    hi Operator      guifg=#9dffff
    hi Keyword       guifg=#ff7edb gui=bold
    hi Exception     guifg=#ff7edb gui=bold
    hi PreProc       guifg=#fede5d
    hi Include       guifg=#fede5d
    hi Define        guifg=#fede5d
    hi Macro         guifg=#fede5d
    hi PreCondit     guifg=#fede5d
    hi Type          guifg=#2fe2f9
    hi StorageClass  guifg=#2fe2f9
    hi Structure     guifg=#2fe2f9
    hi Typedef       guifg=#2fe2f9
    hi Special       guifg=#ff7edb
    hi SpecialChar   guifg=#ff7edb
    hi Tag           guifg=#03edf9
    hi Delimiter     guifg=#b3b1ad
    hi SpecialComment guifg=#fede5d gui=italic
    hi Debug         guifg=#fe4450

    " --- C: формат внутри строк, операторы, структуры ---
    hi cFormat       guifg=#fede5d
    hi cSpecial      guifg=#ff7edb
    hi cOperator     guifg=#9dffff
    hi cStructure    guifg=#2fe2f9
    hi cppInclude    guifg=#fede5d
    hi cppDefine     guifg=#fede5d

    " --- Diff ---
    hi DiffAdd       guifg=#72f1b8 guibg=#2e3a35
    hi DiffChange    guifg=#9dffff guibg=#2e2440
    hi DiffDelete    guifg=#fe4450 guibg=#3a2430
    hi DiffText      guifg=#241b2f guibg=#03edf9 gui=bold
  '';

  programs.vim = {
    enable = true;

    extraConfig = ''
      " Подсветка синтаксиса по типу файла (.c -> C, .nix -> Nix и т.д.)
      syntax on
      filetype plugin indent on

      " Truecolor в kitty: иначе hex-цвета схемы не отображаются
      set termguicolors
      colorscheme cyberpunk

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
