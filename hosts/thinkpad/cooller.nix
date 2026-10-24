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
# уровень на следующем опросе (по умолчанию раз в 5 секунд). Выбранный
# вручную уровень держится до перезагрузки или до "cooller auto".
#
# ВАЖНО: сенсору hwmon обязательно нужен indices. Без него thinkfan
# берёт путь самого каталога hwmon и падает с "Is a directory"
# (проверено по исходнику thinkfan 2.0: yamlconfig.cpp -> hwmon.cpp,
# found_paths_ получает каталог, а read_temps_ читает его как файл).
# indices = [1] — это temp1_input, самый первый датчик чипа.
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
      if systemctl -q is-active thinkfan.service; then
        printf 'служба:  thinkfan работает (авто)\n'
      else
        printf 'служба:  thinkfan остановлен (ручной уровень)\n'
      fi
    }

    restore_auto() {
      # Сначала отпускаем вентилятор прошивке: даже если служба почему-то
      # не поднимется, авто-режим уже включён и перегрева не будет.
      printf 'level auto\n' > "$fan"
      if systemctl start thinkfan.service 2>/dev/null; then
        sleep 1
        printf 'авто включено, обороты: %s\n' "$(rpm)"
      else
        sleep 1
        printf 'авто включено, но служба thinkfan не поднялась. Обороты: %s\n' "$(rpm)" >&2
        printf 'Посмотреть причину: journalctl -u thinkfan -n 20\n' >&2
        return 1
      fi
    }

    pin() {
      systemctl stop thinkfan.service 2>/dev/null || true
      printf '%s\n' "$1" > "$fan"
      sleep 1
      printf '%s, обороты: %s\n' "$1" "$(rpm)"
      printf 'держится до перезагрузки. Вернуть авто: cooller auto\n'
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
      # temp1_input = CPU, temp2_input = GPU (проверено по temp*_label).
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "thinkpad";
        indices = [ 1 2 ];
      }
      # Tctl процессора (Zen+), реальная температура ядер.
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "k10temp";
        indices = [ 1 ];
      }
      # Встроенная Vega: edge.
      {
        type = "hwmon";
        query = "/sys/class/hwmon";
        name = "amdgpu";
        indices = [ 1 ];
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
