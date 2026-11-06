# fish: системная оболочка, оболочка пользователя и HM-настройки.
#
# Имя пользователя не заводится здесь: учётка — в modules/home/account.nix,
# HM-пользователь — в modules/home/default.nix. Здесь то же имя.
#
# Конфиг перенесён из ~/.config/fish/config.fish с CachyOS.
# Функция proxy.fish НЕ перенесена — она ссылалась на путь к базе
# KeePass, который не должен попадать в репозиторий.

{
  lib,
  config,
  pkgs,
  ...
}:

{
  # programs.fish включается именно в системном модуле: проверка NixOS
  # требует его здесь (Home Manager не считается), он же кладёт fish
  # в /etc/shells. defaultUserShell — всем новым пользователям и root.
  programs.fish.enable = true;
  users.defaultUserShell = pkgs.fish;
  users.users.advokat_babayki.shell = pkgs.fish;

  home-manager.users.advokat_babayki.programs.fish = {
      enable = true;
      # Плагины fish. Пакет fish-rainbow удалён из nixpkgs (26.05);
      # его роль (цветные man-страницы) теперь у fishPlugins.grc.
      # В Home Manager плагин описывается как { name, src }.
      plugins = [
        {
          name = "fzf.fish";
          src = pkgs.fishPlugins.fzf-fish;
        }
        {
          name = "grc";
          src = pkgs.fishPlugins.grc;
        }
      ];

      interactiveShellInit = ''
        # Не запускать fastfetch при каждом старте: задерживает промпт.
        # Запустить вручную: fastfetch

        function fish_prompt
            set -l last_status $status
            set -l cyan (set_color 03edf9)
            set -l pink (set_color ff7edb)
            set -l yellow (set_color fede5d)
            set -l green (set_color 72f1b8)
            set -l red (set_color fe4450)
            set -l normal (set_color normal)

            # Иконки из JetBrainsMono Nerd Font (см. modules/fonts.nix)
            set -l folder_icon " "   # nf-fa-folder  U+F115
            set -l git_icon "󰊢 "   # nf-md-git  U+F02A2
            set -l lambda_icon "󰘧 "   # nf-md-language_lambda  U+F0627

            echo ""
            # Первая строка: иконка папки, путь, статус git
            echo -n -s $pink "┌── " $yellow $folder_icon $cyan (prompt_pwd) $normal

            set -l git_info (fish_vcs_prompt)
            if test -n "$git_info"
                echo -n -s $pink " ─ " $green $git_icon $git_info $normal
            end

            echo ""
            # Вторая строка: уголок и лямбда, либо крест при ошибке
            if test $last_status -eq 0
                echo -n -s $pink "└─" $yellow "$lambda_icon " $normal
            else
                echo -n -s $pink "└─" $red "󰅙 " $normal   # nf-md-error  U+F0159
            end
        end

        # Цвета синтаксиса fish
        set -g fish_color_command 03edf9 --bold
        set -g fish_color_param 9dffff
        set -g fish_color_quote fede5d
        set -g fish_color_error fe4450

        # Убираем стандартное приветствие
        set -g fish_greeting ""

        # Функция music (портировано из ~/.config/fish/functions/music.fish)
        function music --description 'alias music=mpv --no-video --volume=50 --shuffle --loop-playlist ~/NAS/Music'
            mpv --no-video --volume=50 --shuffle --loop-playlist ~/NAS/Music $argv
        end
      '';

      # ---- Функции ----
      # tresh = rm, но файлы уходят в корзину freedesktop (её же
      # показывает Dolphin). Флаги rm игнорируются: рекурсия и так есть.
      functions.tresh = {
        description = "переместить файлы в корзину вместо удаления";
        body = ''
          set -l paths (string match -v -- '-*' $argv)
          test (count $paths) -eq 0; and echo 'tresh: missing operand' >&2; and return 1
          trash-put -- $paths
        '';
      };

      # ---- Алиасы ----
      # Опция называется shellAliases (не interactiveShellAliases).
      shellAliases = {
        # Tailscale
        ts-on = "sudo systemctl start tailscaled; and sudo tailscale up";
        ts-off = "sudo tailscale down; and sudo systemctl stop tailscaled";
        ts-st = "tailscale status";
      };
    };
}
