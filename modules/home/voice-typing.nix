# Голосовой ввод: распознавание речи локально и вставка текста в любое
# активное окно. Хоткей Ctrl+Alt+Z начинает запись, повторное нажатие
# останавливает и вставляет распознанный текст туда, где стоит курсор.
#
# ---- Почему faster-whisper, а не whisper.cpp ----
# whisper.cpp — один бинарник, но на Ryzen 7 3700U (4 ядра, AVX2, без
# AVX-512) base-модель даёт заметную паузу. faster-whisper работает на
# CTranslate2 с int8-квантизацией: та же модель base распознаётся в
# несколько раз быстрее, и весь стек лежит в nixpkgs целиком
# (faster-whisper 1.2.1, ctranslate2 4.7.2, onnxruntime для VAD).
# Всё считается локально, ни одного байта наружу не уходит.
#
# Модель скачивается при первом использовании из репозитория Hugging Face
# в ~/.cache/voice-type/huggingface (base — около 145 МБ) и дальше
# работает офлайн. В nix store она не кладётся специально: 145 МБ
# веса, которые меняются раз в месяц, в store только мешают.
#
# ---- Почему НЕ wtype, и почему вставка идёт через буфер обмена ----
# Первый вариант был wtype — он вводит текст через протокол
# zwp_virtual_keyboard_manager_v1. Его в KWin нет: проверено на этой
# системе (KWin 6.6.6), в libkwin.so.6 при 3098 строках zwp_* нет ни
# одной с подстрокой virtual_keyboard. wtype так и отвечает
# "Compositor does not support the virtual keyboard protocol". Это
# ограничение композитора, а не настройка, обойти его нельзя.
#
# Остаётся ydotool: он пишет события напрямую в /dev/uinput, мимо
# протокола. Права на устройство уже есть — logind выставляет ACL
# user:имя:rw- на /dev/uinput для активного пользователя сеанса
# (проверено: getfacl /dev/uinput). Ни группа input, ни udev-правила
# не нужны, конфиг дополнять не пришлось.
#
# Но ydotool отправляет evdev-коды клавиш, а не символы. На этой
# системе он печатает только те клавиши, у которых KWin смог найти
# keysym: Enter (28) и сочетания с Ctrl работают, а одиночные буквы
# теряются (проверено: в файл приёмника пришли только Enter, Ctrl+V
# и Ctrl+Z, ни одной буквы). Печатать по клавише кириллицу вслепую
# бессмысленно — раскладку ydotool не знает.
#
# Поэтому текст идёт через буфер обмена: wl-copy кладёт строку, две
# клавиши Ctrl+V (KEY_LEFTCTRL=29, KEY_V=47) вставляют её. Кириллица
# приходит байт в байт, раскладка значения не имеет, событий ровно
# четыре. Проверено на живом konsole: в файл приёмника попало
# "ВСТАВКА" с русскими буквами без единой потери.
#
# ---- Что умеет voice-type ----
#   voice-type                    переключить запись (это и есть хоткей)
#   voice-type start|stop|cancel   то же по отдельности
#   voice-type status              печатает, идёт ли запись
#   voice-type download-model     скачать модель заранее
#   voice-type model tiny|base|small   сменить модель (или VOICE_TYPE_MODEL)
#
# Настройки через переменные окружения:
#   VOICE_TYPE_MODEL=base        tiny | base | small (base по умолчанию)
#   VOICE_TYPE_LANG=ru           auto для автоопределения
#   VOICE_TYPE_THREADS=4         потоков ctranslate2
#   VOICE_TYPE_NEWLINE=1         жать Enter после вставки
#   VOICE_TYPE_RESTORE_CLIPBOARD=0  не возвращать прежний буфер обмена
#   VOICE_TYPE_DRY_RUN=1         только распознавание, без вставки в окно
#   VOICE_TYPE_MAX_SECONDS=120   потолок одной записи

{
  lib,
  config,
  pkgs,
  ...
}:

let
  # Модель faster-whisper весит 145 МБ и обновляется нечасто, поэтому
  # качается в ~/.cache/voice-type/huggingface, а не лежит в store.
  pythonEnv = pkgs.python3.withPackages (ps: [
    ps.faster-whisper
    ps.numpy
  ]);

  # ---- Распознавание: faster-whisper на numpy ----
  #
  # Скрипт на Python, а не на bash, потому что читать PCM и приводить
  # его к float32 удобно через numpy, и тогда не нужна WAV-обвязка:
  # pw-record с ключом --raw пишет голые сэмплы. Сам код лежит
  # отдельным файлом в assets/, а не строкой в Nix.
  #
  # Обёртка сделана на writeShellApplication, потому что в nixpkgs 26.05
  # из писателей python остались только buildPythonApplication, а
  # здесь не нужен setuptools: достаточно интерпретатора с нужными
  # пакетами.
  transcribePkg = pkgs.writeShellApplication {
    name = "voice-type-transcribe";
    runtimeInputs = [ pythonEnv ];
    text = ''
      exec ${pythonEnv}/bin/python3 ${./assets/voice-type/transcribe.py} "''$@"
    '';
  };

  # Путь именно к файлу, а не к пакету: в скрипте он вызывается как
  # команда, и каталог в этом месте даёт "Это каталог".
  transcribe = "${transcribePkg}/bin/voice-type-transcribe";

  # ---- Оркестратор: состояние записи, уведомления, вставка ----
  #
  # В 26.05 остался только writeShellApplication (Bin-вариант убрали),
  # поэтому путь к программе указываем явно, а не через lib.getExe.
  voiceType = pkgs.writeShellApplication {
    name = "voice-type";
    runtimeInputs = [
      pkgs.wl-clipboard
      pkgs.ydotool
      pkgs.libnotify
      pkgs.pipewire
    ];

    text = ''
      runtime_dir="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
      work_dir="$runtime_dir/voice-type"
      state_file="$work_dir/recording"
      raw_file="$work_dir/audio.raw"
      pid_file="$work_dir/recorder.pid"
      watchdog_file="$work_dir/watchdog.pid"
      lock_file="$work_dir/lock"

      # 16 кГц, моно, s16 — это 32 КБ/с, то есть 120 секунд занимают
      # меньше 4 МБ. Потолок нужен, чтобы забытое нажатие не писало в
      # /run до конца сеанса.
      max_seconds="''${VOICE_TYPE_MAX_SECONDS:-120}"

      model="''${VOICE_TYPE_MODEL:-base}"
      lang="''${VOICE_TYPE_LANG:-ru}"
      threads="''${VOICE_TYPE_THREADS:-4}"

      # Модель идёт из ~/.cache, а не из store: 145 МБ весов, которые
      # меняются раз в месяц, в store только мешают.
      export VOICE_TYPE_CACHE="''${XDG_CACHE_HOME:-$HOME/.cache}"
      export HF_HUB_DISABLE_TELEMETRY=1
      export HF_HUB_DISABLE_PROGRESS_BARS=1
      export VOICE_TYPE_MODEL="$model"
      export VOICE_TYPE_LANG="$lang"
      export VOICE_TYPE_THREADS="$threads"

      # Абсолютный путь к скрипту распознавания: он лежит в store и не
      # обязан быть в PATH.
      transcribe="${transcribe}"

      hotkey="Ctrl+Alt+Z"

      mkdir -p "$work_dir"

      # Один и тот же replace-id для всех уведомлений: каждое следующее
      # заменяет предыдущее, а не кладётся в стопку. Без этого уведомление
      # "Слушаю" осталось бы висеть на экране навсегда, если процесс
      # убить посреди записи.
      notify_id=777

      notify() {
          # $1 срочность, $2 заголовок, $3 текст
          #
          # --expire-time=1000, а не 0: клиентский таймаут в 0 означает
          # "не исчезать никогда", и уведомление висело бы до крестика.
          # Проверено на живой Plasma: 1000 мс убирает уведомление через
          # секунду, тогда как глобальная настройка Plasma держит минимум
          # около 5 с (см. modules/desktop/kde.nix, notificationPopupSeconds).
          notify-send \
              --app-name="Голосовой ввод" \
              --icon=audio-input-microphone \
              --replace-id="$notify_id" \
              --urgency="''$1" \
              --expire-time=1000 \
              "''$2" "''$3" 2>/dev/null || true
      }

      brief() {
          # В уведомлении длинный текст бесполезен, обрезаем.
          local text="''$1"
          if (( ''${#text} > 120 )); then
              text="''${text:0:117}..."
          fi
          printf '%s' "$text"
      }

      kill_pid_file() {
          # $1 — файл с PID. Молчаливый выход: процесс мог уже умереть.
          local file="''$1" pid=""
          if [[ -s $file ]]; then
              pid=$(< "$file")
              if [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null; then
                  kill -TERM "$pid" 2>/dev/null || true
                  local waited=0
                  while kill -0 "$pid" 2>/dev/null && (( waited < 20 )); do
                      sleep 0.05
                      waited=$(( waited + 1 ))
                  done
              fi
              rm -f "$file"
          fi
      }

      start_recording() {
          # Явный start во время записи не должен плодить второй
          # pw-record: toggle в этом случае вызывает stop, а вот
          # `voice-type start` пришёл бы мимо.
          if [[ -e $state_file ]]; then
              notify normal "Уже идёт запись" "Нажми $hotkey ещё раз, чтобы закончить"
              return 0
          fi

          : > "$raw_file"

          # --raw — чистый PCM без заголовка WAV: конвертировать всё
          # равно пришлось бы, а так файл сразу читается numpy.
          # Источник не указываем: PipeWire сам подставит default source,
          # который на этой машине — встроенный микрофон Ryzen.
          # 9>&- обязателен: иначе pw-record унаследует дескриптор,
          # которым держится flock, и следующий voice-type stop будет
          # ждать конца записи вместо того, чтобы её остановить.
          pw-record --raw --rate 16000 --channels 1 --format s16 "$raw_file" 9>&- &
          local recorder=$!
          printf '%s\n' "$recorder" > "$pid_file"
          : > "$state_file"

          # Сторож: если запись забыли остановить, закрываем её сами.
          # 9>&- здесь тоже обязателен, и по той же причине: иначе
          # сторож держит flock все max_seconds секунд, и любая
          # команда voice-type в это время молча ждёт.
          (
              sleep "$max_seconds"
              "''$0" stop
          ) 9>&- &
          printf '%s\n' "$!" > "$watchdog_file"

          notify critical "Слушаю" "Говори, потом $hotkey ещё раз"
      }

      # Кириллица идёт через буфер обмена, а не через нажатия по одной:
      # ydotool не знает раскладку, и буква без keysym в KWin теряется.
      # Две клавиши Ctrl+V работают всегда.
      #
      # KEY_LEFTCTRL=29, KEY_V=47, KEY_ENTER=28 — это коды из
      # input-event-codes.h, они не зависят от раскладки.
      paste_text() {
          local text="''$1" saved="" types="" waited=0

          if [[ ''${VOICE_TYPE_RESTORE_CLIPBOARD:-1} == 1 ]]; then
              types=$(wl-paste --list-types 2>/dev/null || true)
              if [[ $types == *"text/plain"* || $types == *"UTF8_STRING"* ]]; then
                  saved=$(wl-paste --no-newline 2>/dev/null || true)
                  # Огромный буфер (выгрузка лога, кусок кода) тащить
                  # в переменную не нужно.
                  if (( ''${#saved} > 100000 )); then
                      saved=""
                  fi
              fi
          fi

          # wl-copy должен остаться живым: он владеет содержимым, пока
          # его не заменит кто-то ещё. Отдельная сессия и полное
          # перенаправление — иначе он держит канал скрипта открытым.
          setsid wl-copy --type text/plain "$text" </dev/null >/dev/null 2>&1 &

          # Ждём, пока буфер действительно наполнится, иначе Ctrl+V
          # вставит то, что там было до нас.
          while (( waited < 40 )); do
              if [[ $(wl-paste --no-newline 2>/dev/null || true) == "$text" ]]; then
                  break
              fi
              sleep 0.05
              waited=$(( waited + 1 ))
          done

          ydotool key -d 15 29:1 47:1 47:0 29:0

          if [[ ''${VOICE_TYPE_NEWLINE:-0} == 1 ]]; then
              sleep 0.2
              ydotool key -d 15 28:1 28:0
          fi

          if [[ -n $saved ]]; then
              # Приложение уже вставило текст, прежний буфер можно
              # вернуть — он не участвует во вставке.
              sleep 0.8
              setsid wl-copy --type text/plain "$saved" </dev/null >/dev/null 2>&1 &
          fi
      }

      stop_recording() {
          if [[ ! -e $state_file ]]; then
              notify normal "Запись не идёт" "Ничего не вставляю"
              return 0
          fi

          kill_pid_file "$pid_file"
          kill_pid_file "$watchdog_file"
          rm -f "$state_file"

          if [[ ! -s $raw_file ]]; then
              notify normal "Пусто" "Запись без звука"
              return 0
          fi

          notify normal "Распознаю" "Модель $model"

          local text="" status=0
          text=$("$transcribe" "$raw_file") || status=$?

          if (( status == 3 )); then
              notify normal "Не расслышала" "Подойди ближе к микрофону"
              return 0
          fi
          if (( status != 0 )); then
              notify critical "Ошибка распознавания" "Код $status"
              return "$status"
          fi
          if [[ -z $text ]]; then
              notify normal "Пусто" "Ничего не вставила"
              return 0
          fi

          if [[ ''${VOICE_TYPE_DRY_RUN:-0} == 1 ]]; then
              # Только распознавание, без вставки: так проверяют качество
              # и задержку, не трогая содержимое чужих окон.
              printf '%s\n' "$text"
              notify normal "Распознано, вставки нет" "$( brief "$text" )"
              return 0
          fi

          paste_text "$text"
          notify normal "Готово" "$( brief "$text" )"
      }

      cancel_recording() {
          kill_pid_file "$pid_file"
          kill_pid_file "$watchdog_file"
          rm -f "$state_file" "$raw_file"
          notify normal "Отменено" "Запись удалена"
      }

      download_model() {
          local name="''$1"
          notify normal "Скачиваю модель $name" "Первый раз это около 150 МБ"
          if "$transcribe" --preload --model "$name" >/dev/null 2>&1; then
              notify normal "Модель готова" "$name"
          else
              notify critical "Модель не скачалась" "$name — нужна сеть"
              return 1
          fi
      }

      usage() {
          # printf, а не heredoc: в Nix indented-строке закрывающий
          # delimiter heredoc не может стоять с отступом, а тащить
          # текст в нулевую колонку ради этого не хочется.
          printf '%s\n' \
              "voice-type                     начать или закончить запись" \
              "voice-type start               начать запись" \
              "voice-type stop                закончить и вставить текст" \
              "voice-type cancel              выбросить запись" \
              "voice-type status              идёт ли запись" \
              "voice-type download-model      скачать модель заранее" \
              "voice-type model tiny|base|small   сменить модель" \
              "" \
              "Настройки: VOICE_TYPE_MODEL, VOICE_TYPE_LANG," \
              "VOICE_TYPE_THREADS, VOICE_TYPE_NEWLINE=1," \
              "VOICE_TYPE_RESTORE_CLIPBOARD=0."
      }

      main() {
          local action="''${1:-toggle}"

          case "$action" in
              start | stop | cancel | toggle) ;;
              status)
                  if [[ -e $state_file ]]; then
                      echo "идёт запись"
                  else
                      echo "запись не идёт"
                  fi
                  return 0
                  ;;
              download-model)
                  download_model "$model"
                  return 0
                  ;;
              model)
                  # Модель передаётся дальше через переменную окружения,
                  # поэтому проверим её сразу и скачаем, если нет.
                  local name="''${2:-$model}"
                  export VOICE_TYPE_MODEL="$name"
                  download_model "$name"
                  return 0
                  ;;
              -h | --help | help)
                  usage
                  return 0
                  ;;
              *)
                  notify critical "Неизвестная команда" "$action"
                  usage
                  return 2
                  ;;
          esac

          # flock: два быстрых нажатия хоткея не должны поднять две
          # записи или две вставки одновременно.
          exec 9> "$lock_file"
          flock 9

          case "$action" in
              start) start_recording ;;
              stop) stop_recording ;;
              cancel) cancel_recording ;;
              toggle)
                  if [[ -e $state_file ]]; then
                      stop_recording
                  else
                      start_recording
                  fi
                  ;;
          esac
      }

      main "''$@"
    '';
  };
in
{
  home.packages = [
    voiceType
    transcribePkg
  ];

  # ---- Виртуальная клавиатура для вставки ----
  #
  # ydotool 1.x требует отдельный демон: клиент ходит в его сокет.
  # Сокет в $XDG_RUNTIME_DIR, права 0600 — иначе им сможет пользоваться
  # любой процесс этого пользователя.
  systemd.user.services.ydotoold = {
    Unit = {
      Description = "ydotoold — виртуальная клавиатура, вставка текста в активное окно";
      After = [ "graphical-session.target" ];
    };

    Service = {
      # Остатки сокета после аварийного завершения демона не дают
      # следующему запусту занять адрес. Путь сокета у ydotoold по
      # умолчанию — $XDG_RUNTIME_DIR/.ydotool_socket, а %t в systemd
      # подставляет именно этот каталог.
      #
      # rm берём по абсолютному пути: у пользовательского systemd-юнита
      # в PATH есть минимум, и на голое "rm" он падает с 203/EXEC, не
      # дав запуститься даже ExecStart.
      ExecStartPre = "${pkgs.coreutils}/bin/rm -f %t/.ydotool_socket";
      ExecStart = "${pkgs.ydotool}/bin/ydotoold --socket-perm=0600";
      Restart = "on-failure";
      RestartSec = 1;
      # Демон пишет в /dev/uinput и почти ничего не ест.
      NoNewPrivileges = true;
    };

    Install.WantedBy = [ "default.target" ];
  };

  # ---- Хоткей ----
  #
  # Ровно то, что делает сам Plasma в «Горячие клавиши → Добавить
  # команду»: .desktop с X-KDE-GlobalAccel-CommandShortcut и группа в
  # kglobalshortcutsrc. Файл shortcutsrc копируется в ~/.config один раз
  # (modules/desktop/kde.nix) и дальше принадлежит Plasma, поэтому мы
  # не переписываем его целиком, а добавляем свою группу — если её
  # там ещё нет. Иначе перебитая тобой привязка затиралась бы при
  # каждой сборке.
  home.file.".local/share/applications/voice-typing.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Голосовой ввод
    # Абсолютный путь в store, а не имя в PATH: этот .desktop запускает
    # KWin, и в его окружении нет ~/.nix-profile/bin.
    Exec=${voiceType}/bin/voice-type
    Icon=audio-input-microphone
    NoDisplay=true
    StartupNotify=false
    X-KDE-GlobalAccel-CommandShortcut=true
  '';

  home.activation.voiceTypeShortcut = lib.hm.dag.entryAfter [
    "writeBoundary"
    "installPlasmaConfigs"
  ] ''
    # Абсолютные пути: у скрипта активации Home Manager в PATH есть
    # минимум, и ни kwriteconfig6, ни qdbus в нём не находятся. Без
    # этого home-manager.service падает с "command not found".
    kwriteconfig="${pkgs.kdePackages.kconfig}/bin/kwriteconfig6"
    qdbus="${pkgs.kdePackages.qttools}/bin/qdbus"

    shortcuts="$HOME/.config/kglobalshortcutsrc"

    if [[ ! -e $shortcuts ]]; then
      echo "kglobalshortcutsrc не найден — задай Ctrl+Alt+Z вручную: Настройки → Горячие клавиши."
    elif grep -q '^\[voice-typing.desktop\]' "$shortcuts"; then
      echo "Горячая клавиша голосового ввода уже настроена, не трогаем."
    else
      "$kwriteconfig" --file "$shortcuts" --group voice-typing.desktop --key _k_friendly_name "Голосовой ввод"
      "$kwriteconfig" --file "$shortcuts" --group voice-typing.desktop --key _launch "Ctrl+Alt+Z,Ctrl+Alt+Z,Голосовой ввод"
      echo "Горячая клавиша Ctrl+Alt+Z добавлена."
    fi

    # KWin держит раскладку в памяти, а не перечитывает файл на лету.
    "$qdbus" org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true
  '';
}
