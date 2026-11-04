# llama.cpp: локальные LLM через llama-server (OpenAI-совместимый API).
#
# Модели лежат в ~/models/:
#   Qwen3-4B-Q4_K_M.gguf        — быстрая, для OpenCode (2.4 GiB)
#   Qwen3-8B-Q4_K_M.gguf        — умная, для ночных запусков (4.7 GiB)
#
# Сервис запускает llama-server на 127.0.0.1:8080/v1.
# Переключение модели: `local-llm fast|smart|stop|status|bench`
# В OpenCode: провайдер "Local llama.cpp" → модели "Qwen3-4B Fast (local)" / "Qwen3-8B Smart (local)".

{ lib, pkgs, ... }:

let
  llama-cpp = pkgs.llama-cpp;

  # Путь к моделям (хост-путь, читается сервисом напрямую)
  modelsDir = "/home/advokat_babayki/models";

  fastModel = "${modelsDir}/Qwen3-4B-Q4_K_M.gguf";
  smartModel = "${modelsDir}/Qwen3-8B-Q4_K_M.gguf";

  # Общие настройки сервера
  commonArgs = "--host 127.0.0.1 --port 8080 --ctx-size 8192 --threads 8 --batch-size 2048 --ubatch-size 512 --flash-attn auto --mlock";

  # Скрипт-переключатель моделей
  local-llm = pkgs.writeShellScriptBin "local-llm" ''
    #!${pkgs.runtimeShell}
    set -euo pipefail

    MODELS_DIR="''${HOME}/models"
    FAST_MODEL="''${MODELS_DIR}/Qwen3-4B-Q4_K_M.gguf"
    SMART_MODEL="''${MODELS_DIR}/Qwen3-8B-Q4_K_M.gguf"
    PORT=8080
    HOST="127.0.0.1"
    PID_FILE="/tmp/local-llm.pid"
    LOG_FILE="/tmp/local-llm.log"

    llama_server="${llama-cpp}/bin/llama-server"
    llama_bench="${llama-cpp}/bin/llama-bench"

    start_server() {
        local model_path="''$1"
        local label="''$2"
        # 8B модели нужны ~30 сек на warmup, даём запас
        local timeout=60

        if [[ ! -f "''${model_path}" ]]; then
            echo "Модель не найдена: ''${model_path}" >&2
            exit 1
        fi

        if [[ -f "''${PID_FILE}" ]] && kill -0 "$(cat "''${PID_FILE}")" 2>/dev/null; then
            echo "Сервер уже запущен (PID: $(cat "''${PID_FILE}")). Сначала: local-llm stop" >&2
            exit 1
        fi

        echo "Запускаю ''${label} на ''${HOST}:''${PORT}/v1 ..."
        nohup "''${llama_server}" -m "''${model_path}" --host "''${HOST}" --port "''${PORT}" --ctx-size 8192 --threads 8 --batch-size 2048 --ubatch-size 512 --flash-attn auto --mlock >>"''${LOG_FILE}" 2>&1 &
        local pid=''$!
        echo "''${pid}" >"''${PID_FILE}"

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
        rm -f "''${PID_FILE}"
        exit 1
    }

    stop_server() {
        if [[ -f "''${PID_FILE}" ]] && kill -0 "$(cat "''${PID_FILE}")" 2>/dev/null; then
            kill "$(cat "''${PID_FILE}")"
            rm -f "''${PID_FILE}"
            echo "Остановлен."
        else
            echo "Сервер не запущен."
        fi
    }

    status_server() {
        if [[ -f "''${PID_FILE}" ]] && kill -0 "$(cat "''${PID_FILE}")" 2>/dev/null; then
            echo "Запущен (PID: $(cat "''${PID_FILE}"), порт ''${PORT})"
            curl -sf "http://''${HOST}:''${PORT}/health" 2>/dev/null | ${pkgs.jq}/bin/jq . 2>/dev/null || echo "Health endpoint недоступен"
        else
            echo "Остановлен."
        fi
    }

    bench_model() {
        local model_path="''${1:-}"
        if [[ -z "''${model_path}" ]]; then
            model_path="''${FAST_MODEL}"
        fi
        echo "Бенчмарк ''${model_path} ..."
        "''${llama_bench}" -m "''${model_path}" -t 8 -p 512 -n 128 -b 2048 -ub 512 2>&1 | grep -E "(tokens|t/s|ms|eval|gen)"
    }

    case "''${1:-}" in
        fast)
            start_server "''${FAST_MODEL}" "Qwen3-4B (fast)"
            ;;
        smart)
            start_server "''${SMART_MODEL}" "Qwen3-8B (smart)"
            ;;
        stop)
            stop_server
            ;;
        status)
            status_server
            ;;
        bench)
            bench_model "''${2:-}"
            ;;
        *)
            cat <<EOF
Использование: local-llm <команда>

Команды:
  fast      Запустить Qwen3-4B (быстрая, 2.4 GiB, ~3.6 ток/с)
  smart     Запустить Qwen3-8B (умная, 4.7 GiB, ~1-2 ток/с, на ночь)
  stop      Остановить сервер
  status    Показать статус
  bench     Замерить скорость (опционально: путь к модели)

Примеры:
  local-llm fast
  local-llm smart
  local-llm bench ~/models/Qwen3-4B-Q4_K_M.gguf
EOF
            exit 1
            ;;
    esac
  '';
in
{
  # Пакет llama-cpp + скрипт переключения в окружении пользователя
  home-manager.users.advokat_babayki = {
    home.packages = [ llama-cpp local-llm ];

    # User-сервис: быстрая модель по умолчанию
    systemd.user.services.llama-fast = {
      Unit = {
        Description = "llama.cpp server (Qwen3-4B fast)";
        After = [ "network.target" ];
      };
      Service = {
        ExecStart = "${llama-cpp}/bin/llama-server -m ${fastModel} ${commonArgs}";
        Restart = "on-failure";
        RestartSec = 5;
        MemoryLimit = "6G";
        CPUAffinity = "0-7";
        Nice = -5;
      };
      Install.WantedBy = [ "default.target" ];
    };

    # User-сервис: умная модель (ручной запуск: local-llm smart)
    systemd.user.services.llama-smart = {
      Unit = {
        Description = "llama.cpp server (Qwen3-8B smart)";
        After = [ "network.target" ];
      };
      Service = {
        ExecStart = "${llama-cpp}/bin/llama-server -m ${smartModel} ${commonArgs}";
        Restart = "on-failure";
        RestartSec = 5;
        MemoryLimit = "6G";
        CPUAffinity = "0-7";
        Nice = -5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}