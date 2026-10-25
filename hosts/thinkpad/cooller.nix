# Вентилятор ThinkPad E495: авто от прошивки + ручная команда.
#
# Авторежим — родной, от EC (Embedded Controller) в прошивке ноутбука.
# Это ровно то поведение, что было до установки thinkfan: прошивка сама
# плавно гоняет обороты, без ступенек. Включается записью "level auto"
# в /proc/acpi/ibm/fan, и это же состояние действует после загрузки.
#
# thinkfan здесь больше нет. Именно он и давал рывки и лишние раскрутки:
# демон раз в 5 секунд сам выбирал ступень 0-7 по температуре, а не отдавал
# вентилятор прошивке. Кривая 0-7 никогда не сравнится с EC, который видит
# всю плату целиком.
#
# Для ручного управления нужен только thinkpad_acpi с fan_control=1: без
# него /proc/acpi/ibm/fan только читается, и команды "level" не принимаются
# (проверено: /sys/module/thinkpad_acpi/parameters/fan_control = N).
#
# Ручной уровень держится до перезагрузки или до "cooller auto". Watchdog
# ядра после перезагрузки выключен (fan_watchdog=0), поэтому уровень
# не сбросится сам. Если хотите ограничить время — watchdog <секунды>.
#
# ВАЖНО: options thinkpad_acpi применяются при загрузке модуля.
# После первого nixos-rebuild switch нужна перезагрузка.

{
  lib,
  config,
  pkgs,
  ...
}:

let
  # Скрипт под root: пишет в /proc/acpi/ibm/fan.
  # Вынесен отдельно, чтобы правило sudo ссылалось ровно на него.
  apply = pkgs.writeShellScript "cooller-apply" ''
    export PATH=/run/current-system/sw/bin:/run/wrappers/bin

    set -eu

    fan=/proc/acpi/ibm/fan
    want=status

    usage() {
      printf '%s\n' \
        'cooller — вентилятор ThinkPad' \
        "" \
        '  cooller         показать текущие обороты и режим' \
        '  cooller 3       зафиксировать уровень 3 (0-7)' \
        '  cooller full    на максимум' \
        '  cooller auto    вернуть автоматику прошивки' \
        "" \
        'Уровень держится до перезагрузки или до "cooller auto".'
    }

    while [ $# -gt 0 ]; do
      case "$1" in
        -h|--help|help)
          usage
          exit 0
          ;;
        *)
          want="$1"
          shift
          ;;
      esac
    done

    rpm() { awk '/^speed:/{print $2}' "$fan"; }
    lvl() { awk '/^level:/{print $2}' "$fan"; }

    show() {
      printf 'обороты: %s\n' "$(rpm)"
      printf 'режим:   %s\n' "$(lvl)"
    }

    set_level() {
      printf '%s\n' "$1" > "$fan"
      sleep 1
      printf '%s, обороты: %s\n' "$1" "$(rpm)"
    }

    case "$want" in
      status|"") show ;;
      auto) set_level "level auto" ;;
      full) set_level "level full-speed" ;;
      0|1|2|3|4|5|6|7) set_level "level $want" ;;
      *)
        printf "cooller: не понимаю '%s'. cooller -h — справка.\n" "$want" >&2
        exit 2
        ;;
    esac
  '';

  # Пользовательская обёртка: чтение состояния и справка не требуют root,
  # запись уровня — требует.
  cooller = pkgs.writeShellScriptBin "cooller" ''
    case "''${1:-status}" in
      status|"") exec ${apply} status ;;
      -h|--help|help) exec ${apply} "$@" ;;
    esac
    exec sudo ${apply} "$@"
  '';
in
{
  # fan_control=1 открывает запись в /proc/acpi/ibm/fan, но сам режим
  # остаётся "auto": прошивка рулит оборотами, как и до установки.
  # types.lines склеивает это с блоком в modules/networking.nix.
  boot.extraModprobeConfig = ''
    options thinkpad_acpi experimental=1 fan_control=1
  '';

  environment.systemPackages = [ cooller ];

  # Без пароля — только этот скрипт и только этому пользователю.
  security.sudo.extraRules = [
    {
      users = [ "advokat_babayki" ];
      commands = [
        {
          command = "${apply}";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];
}
