# llama.cpp: локальные LLM через llama-server (OpenAI-совместимый API).
#
# Модели лежат в ~/models/:
#   Qwen2.5-1.5B-Q4_K_M.gguf    — fast (~5 ток/с), для OpenCode (1.1 GiB)
#   Qwen3-4B-Q4_K_M.gguf        — balanced (~2 ток/с), 2.4 GiB
#   Qwen3-8B-Q4_K_M.gguf        — smart (~1 ток/с), 4.7 GiB
#   Qwen3-4B-Q3_K_M.gguf        — balanced Q3 (~1.5 ток/с), 2.0 GiB
#   Qwen3-8B-Q3_K_M.gguf        — smart Q3 (~1 ток/с), 3.3 GiB
#
# Сервис запускает llama-server на 127.0.0.1:8080/v1.
# Переключение модели: `local-llm fast|balanced|smart|q3-balanced|q3-smart|stop|status|bench`
# В OpenCode: провайдер "Local llama.cpp" → одна модель "Local LLM (auto)" на 127.0.0.1:8080/v1.
#
# ⚠️ ОГРАНИЧЕНИЕ ЖЕЛЕЗА: Ryzen 7 3700U (4C/8T mobile) — макс. 5-6 ток/с на 1.5B модели.
# 40+ ток/с невозможны без дискретного GPU. Для скорости — используй веб-провайдеры.

{ lib, pkgs, ... }:

let
  llama-cpp = pkgs.llama-cpp;

  # Путь к моделям (хост-путь, читается сервисом напрямую)
  modelsDir = "/home/advokat_babayki/models";

  fastModel = "${modelsDir}/Qwen2.5-1.5B-Q4_K_M.gguf";
  balancedModel = "${modelsDir}/Qwen3-4B-Q4_K_M.gguf";
  smartModel = "${modelsDir}/Qwen3-8B-Q4_K_M.gguf";
  q3BalancedModel = "${modelsDir}/Qwen3-4B-Q3_K_M.gguf";
  q3SmartModel = "${modelsDir}/Qwen3-8B-Q3_K_M.gguf";

  # Общие настройки сервера (уменьшен ctx/batch для скорости)
  commonArgs = "--host 127.0.0.1 --port 8080 --ctx-size 4096 --threads 8 --batch-size 512 --ubatch-size 256 --flash-attn auto --no-mmap";

  # Скрипт-переключатель моделей
  local-llm = pkgs.writeShellScriptBin "local-llm" ''
    #!${pkgs.runtimeShell}
    set -euo pipefail

    MODELS_DIR="''${HOME}/models"
    FAST_MODEL="''${MODELS_DIR}/Qwen2.5-1.5B-Q4_K_M.gguf"
    BALANCED_MODEL="''${MODELS_DIR}/Qwen3-4B-Q4_K_M.gguf"
    SMART_MODEL="''${MODELS_DIR}/Qwen3-8B-Q4_K_M.gguf"
    Q3_BALANCED_MODEL="''${MODELS_DIR}/Qwen3-4B-Q3_K_M.gguf"
    Q3_SMART_MODEL="''${MODELS_DIR}/Qwen3-8B-Q3_K_M.gguf"
    PORT=8080
    HOST="127.0.0.1"
    PID_FILE="/tmp/local-llm.pid"
    LOG_FILE="/tmp/local-llm.log"

    llama_server="${llama-cpp}/bin/llama-server"
    llama_bench="${llama-cpp}/bin/llama-bench"
    ss_cmd="${pkgs.iproute2}/bin/ss"
    fuser_cmd="${pkgs.psmisc}/bin/fuser"

    start_server() {
        local model_path="''$1"
        local label="''$2"
        # 8B модели нужны ~2-3 мин на warmup, даём запас
        local timeout=180
        if [[ "''${model_path}" == *"8B"* ]] || [[ "''${model_path}" == *"8b"* ]]; then
            timeout=180
        fi

        if [[ ! -f "''${model_path}" ]]; then
            echo "Модель не найдена: ''${model_path}" >&2
            exit 1
        fi

        # Если порт занят — пробуем освободить
        if "''${ss_cmd}" -ltn "sport = :''${PORT}" 2>/dev/null | grep -q ":''${PORT}"; then
            echo "Порт ''${PORT} занят, освобождаю..." >&2
            "''${fuser_cmd}" -k "''${PORT}/tcp" 2>/dev/null || true
            wait_port_free "''${PORT}" || { echo "Не удалось освободить порт ''${PORT}" >&2; exit 1; }
        fi

        if [[ -f "''${PID_FILE}" ]] && kill -0 "$(cat "''${PID_FILE}")" 2>/dev/null; then
            echo "Сервер уже запущен (PID: $(cat "''${PID_FILE}")). Сначала: local-llm stop" >&2
            exit 1
        fi

        echo "Запускаю ''${label} на ''${HOST}:''${PORT}/v1 ..."
        # stdin из /dev/null — иначе сервер умирает при закрытии терминала
        nohup "''${llama_server}" -m "''${model_path}" --host "''${HOST}" --port "''${PORT}" --ctx-size 4096 --threads 8 --batch-size 512 --ubatch-size 256 --flash-attn auto --no-mmap < /dev/null >>"''${LOG_FILE}" 2>&1 &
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
        if [[ -f "''${PID_FILE}" ]] && kill -0 "$(cat "''${PID_FILE}")" 2>/dev/null; then
            kill "$(cat "''${PID_FILE}")"
            # Ждём, пока порт освободится
            if wait_port_free "''${PORT}"; then
                rm -f "''${PID_FILE}"
                echo "Остановлен."
            else
                echo "Предупреждение: порт ''${PORT} всё ещё занят после остановки." >&2
                rm -f "''${PID_FILE}"
            fi
        else
            # На случай, если PID файл есть, но процесс мёртв — чистим и проверяем порт
            if [[ -f "''${PID_FILE}" ]]; then
                rm -f "''${PID_FILE}"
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
            start_server "''${FAST_MODEL}" "Qwen2.5-1.5B (fast, ~5 ток/с)"
            ;;
        balanced)
            start_server "''${BALANCED_MODEL}" "Qwen3-4B (balanced, ~2 ток/с, 2.4 GiB)"
            ;;
        smart)
            start_server "''${SMART_MODEL}" "Qwen3-8B (smart, ~1 ток/с, 4.7 GiB)"
            ;;
        q3-balanced)
            start_server "''${Q3_BALANCED_MODEL}" "Qwen3-4B-Q3_K_M (q3 balanced, ~1.5 ток/с, 2.0 GiB)"
            ;;
        q3-smart)
            start_server "''${Q3_SMART_MODEL}" "Qwen3-8B-Q3_K_M (q3 smart, ~1 ток/с, 3.3 GiB)"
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
  fast         Запустить Qwen2.5-1.5B (fast, 1.1 GiB, ~5 ток/с)
  balanced     Запустить Qwen3-4B (balanced, 2.4 GiB, ~2 ток/с)
  smart        Запустить Qwen3-8B (smart, 4.7 GiB, ~1 ток/с)
  q3-balanced  Запустить Qwen3-4B-Q3_K_M (q3 balanced, 2.0 GiB, ~1.5 ток/с)
  q3-smart     Запустить Qwen3-8B-Q3_K_M (q3 smart, 3.3 GiB, ~1 ток/с)
  stop         Остановить сервер
  status       Показать статус
  bench        Замерить скорость (опционально: путь к модели)

Примеры:
  local-llm fast
  local-llm smart
  local-llm bench ~/models/Qwen2.5-1.5B-Q4_K_M.gguf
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
        Description = "llama.cpp server (Qwen2.5-1.5B fast)";
        After = [ "network.target" ];
      };
      Service = {
        ExecStart = "${llama-cpp}/bin/llama-server -m ${fastModel} ${commonArgs}";
        StandardInput = "null";
        Restart = "on-failure";
        RestartSec = 5;
        MemoryLimit = "6G";
        CPUAffinity = "0-7";
        Nice = -5;
      };
      Install.WantedBy = [ "default.target" ];
    };

    # User-сервис: сбалансированная модель
    systemd.user.services.llama-balanced = {
      Unit = {
        Description = "llama.cpp server (Qwen3-4B balanced)";
        After = [ "network.target" ];
      };
      Service = {
        ExecStart = "${llama-cpp}/bin/llama-server -m ${balancedModel} ${commonArgs}";
        StandardInput = "null";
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
        StandardInput = "null";
        Restart = "on-failure";
        RestartSec = 5;
        MemoryLimit = "6G";
        CPUAffinity = "0-7";
        Nice = -5;
      };
      Install.WantedBy = [ "default.target" ];
    };

    # User-сервис: Q3 баланс
    systemd.user.services.llama-q3-balanced = {
      Unit = {
        Description = "llama.cpp server (Qwen3-4B Q3 balanced)";
        After = [ "network.target" ];
      };
      Service = {
        ExecStart = "${llama-cpp}/bin/llama-server -m ${q3BalancedModel} ${commonArgs}";
        StandardInput = "null";
        Restart = "on-failure";
        RestartSec = 5;
        MemoryLimit = "6G";
        CPUAffinity = "0-7";
        Nice = -5;
      };
      Install.WantedBy = [ "default.target" ];
    };

    # User-сервис: Q3 умная
    systemd.user.services.llama-q3-smart = {
      Unit = {
        Description = "llama.cpp server (Qwen3-8B Q3 smart)";
        After = [ "network.target" ];
      };
      Service = {
        ExecStart = "${llama-cpp}/bin/llama-server -m ${q3SmartModel} ${commonArgs}";
        StandardInput = "null";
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