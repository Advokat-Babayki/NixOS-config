# Вентилятор ThinkPad E495: автоматическая кривая + ручная команда.
#
# Автоматика — thinkfan 2.0 (services.thinkfan из nixpkgs): демон читает
# датчики и пишет уровни 0-7 в /proc/acpi/ibm/fan. Модуль сам добавляет
# "options thinkpad_acpi experimental=1 fan_control=1" в modprobe.d —
# без fan_control=1 ядро не даёт писать в файл вентилятора (проверено:
# до включения /sys/module/thinkpad_acpi/parameters/fan_control = N).
#
# Ручное управление — команда cooller. Она пишет в тот же файл, поэтому
# перед ручной установкой останавливает thinkfan, иначе демон перезапишет
# уровень на следующем опросе (по умолчанию раз в 5 секунд).
#
# Уровни ручного режима ограничены по времени: забытый низкий уровень
# под нагрузкой — это перегрев. Через 10 минут авто включается обратно.
#
# Датчики в простом режиме thinkfan берёт максимум по всем сенсорам.
# k10temp Tctl на этой машине на 5-7 градусов выше, чем CPU в hwmon
# thinkpad (проверено: 67.6 против 60.0), поэтому кривая сдвинута
# относительно дефолтной в модуле.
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
  # Скрипт под root: пишет в /proc/acpi/ibm/fan, дёргает systemctl.
  # Вынесен отдельно, чтобы правило sudo ссылалось ровно на него.
  apply = pkgs.writeShellScript "cooller-apply" ''
    export PATH=/run/current-system/sw/bin:/run/wrappers/bin

    set -eu

    fan=/proc/acpi/ibm/fan
    unit=cooller-restore
    timeout_min=10
    want=status

    usage() {
      printf '%s\n' \
        'cooller — вентилятор ThinkPad' \
        "" \
        '  cooller         показать текущие обороты и режим' \
        '  cooller 3       зафиксировать уровень 3 (0-7)' \
        '  cooller full    на максимум' \
        '  cooller auto    вернуть автоматику' \
        "" \
        'Ручной уровень держится 10 минут, потом авто возвращается само.' \
        'Другое время: cooller -t 30 3   (0 — держать до cooller auto)'
    }

    while [ $# -gt 0 ]; do
      case "$1" in
        -t)
          if [ $# -lt 2 ]; then
            printf 'cooller: после -t нужно число минут\n' >&2
            exit 2
          fi
          timeout_min="$2"
          shift 2
          ;;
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
      if systemctl -q is-active thinkfan.service; then
        printf 'служба:  thinkfan работает (авто)\n'
      else
        printf 'служба:  thinkfan остановлен (ручной уровень)\n'
      fi
    }

    drop_timer() {
      systemctl stop "$unit.timer" 2>/dev/null || true
      systemctl reset-failed "$unit.service" 2>/dev/null || true
    }

    restore_auto() {
      drop_timer
      printf 'level auto\n' > "$fan"
      systemctl start thinkfan.service
      sleep 1
      printf 'авто включено, обороты: %s\n' "$(rpm)"
    }

    pin() {
      systemctl stop thinkfan.service 2>/dev/null || true
      printf '%s\n' "$1" > "$fan"
      if [ "$timeout_min" -gt 0 ] 2>/dev/null; then
        drop_timer
        systemd-run --quiet --collect --unit="$unit" \
          --on-active="''${timeout_min}min" "$0" -t 0 auto
      fi
      sleep 1
      printf '%s, обороты: %s\n' "$1" "$(rpm)"
      if [ "$timeout_min" -gt 0 ] 2>/dev/null; then
        printf 'через %s мин вернётся авто. Вернуть сразу: cooller auto\n' "$timeout_min"
      fi
    }

    case "$want" in
      status|"") show ;;
      auto) restore_auto ;;
      full) pin "level full-speed" ;;
      0|1|2|3|4|5|6|7) pin "level $want" ;;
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
  services.thinkfan = {
    enable = true;

    sensors = [
      # CPU глазами EC — по этому датчику вентилятором рулит сама прошивка.
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "thinkpad";
      }
      # Tctl процессора (Zen+), реальная температура ядер.
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "k10temp";
      }
      # Встроенная Vega: edge/junction/mem, берётся максимум.
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "amdgpu";
      }
    ];

    # [уровень, ниже этого шагаем вниз, выше — вверх].
    # Соседние ступени перекрываются: это гистерезис, иначе вентилятор
    # дёргается на границе.
    levels = [
      [ 0 0 52 ]
      [ 1 50 58 ]
      [ 2 56 64 ]
      [ 3 62 70 ]
      [ 4 68 76 ]
      [ 5 74 82 ]
      [ 6 80 88 ]
      [ 7 86 95 ]
      [ "level auto" 92 32767 ]
    ];
  };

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
