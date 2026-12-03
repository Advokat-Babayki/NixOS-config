# llama.cpp: локальные LLM через llama-server (OpenAI-совместимый API).
#
# Модели в ~/models/:
#   Qwen3.5-0.8B-Q4_K_M.gguf  — ultra (~30 ток/с по замеру, 0.5 ГиБ)
#   Nanbeige4.2-3B-Q4_K_M.gguf — nano (~5.3 ток/с, 2.5 ГиБ, агентские бенчи выше Qwen3.5-9B)
#   Ornith-1.5-9B-Q4_K_M.gguf — smart (~4.5 ток/с, 5.8 ГиБ, SWE-bench Verified 70.6)
#
# Сборка из unstable: в стабильном nixpkgs 26.05 llama-cpp 9190 без архитектуры
# nanbeige; 0.6.0 её знает. Vulkan-вариант обязателен: CPU-сборка с BLAS на этой
# машине давала 1.5 ток/с на 4B против 7.6 ток/с через Vega 10 (-ngl 99).
#
# llama-server слушает 127.0.0.1:8080 напрямую; strip-tools-proxy удалён —
# --jinja сам разбирает tool calls по шаблону модели.
# Переключение: `local-llm ultra|nano|smart|stop|status|progress|bench`.

{ lib, pkgs, nixpkgs-unstable, ... }:

let
  llama-cpp = nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.llama-cpp-vulkan;

  port = 8080;

  # Скрипт-переключатель моделей
  local-llm = pkgs.writeShellScriptBin "local-llm" ''
    #!${pkgs.runtimeShell}
    set -euo pipefail

    MODELS_DIR="''${HOME}/models"
    ULTRA_MODEL="''${MODELS_DIR}/Qwen3.5-0.8B-Q4_K_M.gguf"
    NANO_MODEL="''${MODELS_DIR}/Nanbeige4.2-3B-Q4_K_M.gguf"
    SMART_MODEL="''${MODELS_DIR}/Ornith-1.5-9B-Q4_K_M.gguf"
    PORT=${toString port}
    HOST="127.0.0.1"
    LLAMA_PID_FILE="/tmp/local-llm-llama.pid"
    LOG_FILE="/tmp/local-llm.log"

    llama_server="${llama-cpp}/bin/llama-server"
    llama_bench="${llama-cpp}/bin/llama-bench"
    ss_cmd="${pkgs.iproute2}/bin/ss"
    fuser_cmd="${pkgs.psmisc}/bin/fuser"

    # 32k — под системный промпт OpenCode; KV в q8_0 вдвое дешевле fp16.
    COMMON_FLAGS=(-ngl 99 --jinja --flash-attn on -c 32768
      --cache-type-k q8_0 --cache-type-v q8_0
      --threads 4 --threads-batch 8 --timeout 3600)

    start_server() {
        local model_path="''$1"
        local label="''$2"
        shift 2
        local extra=("''$@")
        # 9B на 32k контексте грузится не мгновенно
        local timeout=180

        if [[ ! -f "''${model_path}" ]]; then
            echo "Модель не найдена: ''${model_path}" >&2
            exit 1
        fi

        if [[ -f "''${LLAMA_PID_FILE}" ]] || "''${ss_cmd}" -ltn "sport = :''${PORT}" 2>/dev/null | grep -q ":''${PORT}"; then
            stop_server >/dev/null
        fi

        echo "Запускаю ''${label} на ''${HOST}:''${PORT}/v1 ..."
        # stdin из /dev/null — иначе сервер умирает при закрытии терминала
        nohup "''${llama_server}" -m "''${model_path}" --host "''${HOST}" --port "''${PORT}" \
            "''${COMMON_FLAGS[@]}" "''${extra[@]}" < /dev/null >>"''${LOG_FILE}" 2>&1 &
        local pid=''$!
        echo "''${pid}" >"''${LLAMA_PID_FILE}"

        for i in $(seq 1 ''${timeout}); do
            if curl -sf "http://''${HOST}:''${PORT}/health" >/dev/null 2>&1; then
                echo "Готово. API: http://''${HOST}:''${PORT}/v1"
                echo "Лог: tail -f ''${LOG_FILE}"
                return 0
            fi
            sleep 1
        done

        echo "Сервер не запустился за ''${timeout} сек. Лог:" >&2
        tail -20 "''${LOG_FILE}" >&2
        kill "''${pid}" 2>/dev/null || true
        rm -f "''${LLAMA_PID_FILE}"
        exit 1
    }

    # Ждёт освобождения порта
    wait_port_free() {
        local port="''$1"
        local timeout=30
        for i in $(seq 1 ''${timeout}); do
            if ! "''${ss_cmd}" -ltn "sport = :''${port}" 2>/dev/null | grep -q ":''${port}"; then
                return 0
            fi
            sleep 1
        done
        return 1
    }

    stop_server() {
        if [[ -f "''${LLAMA_PID_FILE}" ]] && kill -0 "$(cat "''${LLAMA_PID_FILE}")" 2>/dev/null; then
            kill "$(cat "''${LLAMA_PID_FILE}")"
            if wait_port_free "''${PORT}"; then
                rm -f "''${LLAMA_PID_FILE}"
                echo "Остановлен."
            else
                echo "Предупреждение: порт ''${PORT} всё ещё занят после остановки." >&2
                rm -f "''${LLAMA_PID_FILE}"
            fi
        else
            if [[ -f "''${LLAMA_PID_FILE}" ]]; then
                rm -f "''${LLAMA_PID_FILE}"
            fi
            if wait_port_free "''${PORT}"; then
                echo "Сервер не запущен (порт свободен)."
            else
                echo "Порт ''${PORT} занят, но PID файла нет. Попытка убить процесс на порту..."
                "''${fuser_cmd}" -k "''${PORT}/tcp" 2>/dev/null || true
                wait_port_free "''${PORT}" && echo "Порт освобождён." || echo "Не удалось освободить порт." >&2
            fi
        fi
    }

    status_server() {
        if [[ -f "''${LLAMA_PID_FILE}" ]] && kill -0 "$(cat "''${LLAMA_PID_FILE}")" 2>/dev/null; then
            echo "llama-server: запущен (PID: $(cat "''${LLAMA_PID_FILE}"), порт ''${PORT})"
            curl -sf "http://''${HOST}:''${PORT}/health" 2>/dev/null | ${pkgs.jq}/bin/jq . 2>/dev/null || echo "Health endpoint недоступен"
            "''${ss_cmd}" -ltnp 2>/dev/null | grep ":''${PORT}" || true
        else
            echo "llama-server: остановлен"
        fi
    }

    # Одна строка о текущем префилле (чтении промпта моделью) из лога llama.
    progress_server() {
        local line
        line=$("${pkgs.gnugrep}/bin/grep" 'prompt processing' "''${LOG_FILE}" 2>/dev/null | tail -1)
        if [[ -z "''${line}" ]]; then
            echo "Префилл ещё не начинался."
            return 0
        fi
        printf '%s\n' "''${line}" | ${pkgs.gawk}/bin/awk '{
            if (match($0, /n_tokens = *[0-9]+/)) { n = substr($0, RSTART, RLENGTH); gsub(/[^0-9]/, "", n) }
            if (match($0, /progress = *[0-9.]+/)) { p = substr($0, RSTART, RLENGTH); sub(/.*= */, "", p) }
            if (match($0, /[0-9.]+ tokens per second/)) { s = substr($0, RSTART, RLENGTH); sub(/ .*/, "", s) }
            if (p > 0 && n > 0) printf "префилл %d%% (%d/%d токенов), %s ток/с\n", p * 100, n, n / p, s
            else printf "префилл: %s\n", $0
        }'
    }

    bench_model() {
        local model_path="''${1:-}"
        if [[ -z "''${model_path}" ]]; then
            model_path="''${SMART_MODEL}"
        fi
        echo "Бенчмарк ''${model_path} ..."
        "''${llama_bench}" -m "''${model_path}" -ngl 99 -t 4 -p 512 -n 128 2>&1 | grep -E "(tokens|t/s|ms|eval|gen)"
    }

    case "''${1:-}" in
        ultra)
            start_server "''${ULTRA_MODEL}" "Qwen3.5-0.8B (ultra, ~30 ток/с)" \
                --reasoning-budget 0
            ;;
        nano)
            # Без thinking-блока: с бюджетом 512 на 5.3 ток/с один ход агента думает ~1.5 мин.
            start_server "''${NANO_MODEL}" "Nanbeige4.2-3B (nano, ~5.3 ток/с)" \
                --temp 0.6 --top-p 0.95 --top-k 20 --reasoning-budget 0
            ;;
        smart)
            start_server "''${SMART_MODEL}" "Ornith-1.5-9B (smart, ~4.5 ток/с)" \
                --temp 0.6 --top-p 0.95 --top-k 20 --reasoning-budget 1024
            ;;
        stop)
            stop_server
            ;;
        status)
            status_server
            ;;
        progress)
            progress_server
            ;;
        bench)
            bench_model "''${2:-}"
            ;;
        *)
            cat <<EOF
Использование: local-llm <команда>

Команды:
  ultra        Qwen3.5-0.8B (0.5 ГиБ, ~30 ток/с) — быстрый чат
  nano         Nanbeige4.2-3B (2.5 ГиБ, ~5.3 ток/с) — рабочий агент
  smart        Ornith-1.5-9B (5.8 ГиБ, ~4.5 ток/с) — максимум качества
  stop         Остановить сервер
  status       Показать статус
  progress     Показать префилл текущего запроса
  bench        Замерить скорость (опционально: путь к модели)

Примеры:
  local-llm nano
  local-llm smart
  watch -n2 local-llm progress
  local-llm bench ~/models/Ornith-1.5-9B-Q4_K_M.gguf
EOF
            exit 1
            ;;
    esac
  '';
in
{
  # Пакет llama-cpp + скрипт переключения в окружении пользователя.
  # Прокси больше не нужен: tool calls разбирает сам llama-server через --jinja.
  home-manager.users.advokat_babayki = {
    home.packages = [ llama-cpp local-llm ];
  };
}
