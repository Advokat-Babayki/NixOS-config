# llama.cpp: локальные LLM через llama-server (OpenAI-совместимый API).
#
# Модели лежат в ~/models/:
#   Qwen2.5-1.5B-Q4_K_M.gguf    — fast (~5 ток/с), для OpenCode и pi (1.1 GiB)
#   Qwen3-4B-Q4_K_M.gguf        — balanced (~2 ток/с), 2.4 GiB
#   Qwen3-8B-Q4_K_M.gguf        — smart (~1 ток/с), 4.7 GiB
#   Qwen3-4B-Q3_K_M.gguf        — balanced Q3 (~1.5 ток/с), 2.0 GiB
#
# llama-server слушает на 127.0.0.1:8082 (внутренний). Tool calls для pi
# идут через jinja-шаблон модели. Прокси на 127.0.0.1:8080 вырезает tools
# для OpenCode: его JSON-схемы llama.cpp не принимает.
# Переключение модели: `local-llm fast|balanced|smart|q3-balanced|stop|status|bench`
# В OpenCode: провайдер "Local llama.cpp" → одна модель "Local LLM (auto)" на 127.0.0.1:8080/v1.
# В pi: провайдер llama-local → та же "Local LLM (auto)", но на 127.0.0.1:8082/v1 и с tools.
#
# ⚠️ ОГРАНИЧЕНИЕ ЖЕЛЕЗА: Ryzen 7 3700U (4C/8T mobile) — макс. 5-6 ток/с на 1.5B модели.
# 40+ ток/с невозможны без дискретного GPU. Для скорости — используй веб-провайдеры.

{ lib, pkgs, ... }:

let
  llama-cpp = pkgs.llama-cpp;

  # llama-server слушает на 8082 (внутренний), прокси на 8080 (внешний для OpenCode)
  llamaPort = 8082;
  proxyPort = 8080;

  # Прокси-скрипт: убирает tools из запросов к /v1/responses
  strip-tools-proxy = pkgs.writeShellScriptBin "strip-tools-proxy" ''
    #!${pkgs.runtimeShell}
    # Прокси, который удаляет поле "tools" из JSON-запросов перед отправкой в llama.cpp
    # llama.cpp не поддерживает function calling и валится на невалидных JSON-схемах инструментов
    exec ${pkgs.nodejs}/bin/node -e '
      const http = require("http");
      const llamaPort = ${toString llamaPort};
      const proxyPort = ${toString proxyPort};

      const server = http.createServer((req, res) => {
        req.setEncoding("utf8");
        let body = "";
        req.on("data", chunk => { body += chunk; });
        req.on("end", () => {
          let parsedBody;
          try {
            parsedBody = JSON.parse(body);
            if (parsedBody.tools) {
              delete parsedBody.tools;
              body = JSON.stringify(parsedBody);
            }
          } catch (e) {
            // Not JSON, pass through
          }

          const options = {
            hostname: "127.0.0.1",
            port: llamaPort,
            path: req.url,
            method: req.method,
            headers: req.headers
          };
          options.headers["content-length"] = Buffer.byteLength(body);

          const proxyReq = http.request(options, (proxyRes) => {
            res.writeHead(proxyRes.statusCode, proxyRes.headers);
            proxyRes.pipe(res);
          });

          proxyReq.on("error", (e) => {
            console.error("Proxy error:", e);
            if (!res.writableEnded) {
              res.writeHead(500);
              res.end("Proxy error");
            }
          });

          proxyReq.write(body);
          proxyReq.end();
        });
      });

      server.listen(proxyPort, "127.0.0.1", () => console.log("Strip-tools proxy on 127.0.0.1:" + proxyPort + " -> llama.cpp on " + llamaPort));
    '
  '';

  # Скрипт-переключатель моделей
  local-llm = pkgs.writeShellScriptBin "local-llm" ''
    #!${pkgs.runtimeShell}
    set -euo pipefail

    MODELS_DIR="''${HOME}/models"
    FAST_MODEL="''${MODELS_DIR}/Qwen2.5-1.5B-Q4_K_M.gguf"
    BALANCED_MODEL="''${MODELS_DIR}/Qwen3-4B-Q4_K_M.gguf"
    SMART_MODEL="''${MODELS_DIR}/Qwen3-8B-Q4_K_M.gguf"
    Q3_BALANCED_MODEL="''${MODELS_DIR}/Qwen3-4B-Q3_K_M.gguf"
    LLAMA_PORT=8082
    PROXY_PORT=8080
    HOST="127.0.0.1"
    LLAMA_PID_FILE="/tmp/local-llm-llama.pid"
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

        if [[ ! -f "''${model_path}" ]]; then
            echo "Модель не найдена: ''${model_path}" >&2
            exit 1
        fi

        if [[ -f "''${LLAMA_PID_FILE}" ]] || "''${ss_cmd}" -ltn "sport = :''${LLAMA_PORT}" 2>/dev/null | grep -q ":''${LLAMA_PORT}"; then
            stop_server >/dev/null
        fi

        echo "Запускаю ''${label} на ''${HOST}:''${PROXY_PORT}/v1 (llama на ''${LLAMA_PORT})..."
        # stdin из /dev/null — иначе сервер умирает при закрытии терминала
        # --timeout 3600: дефолтные 600 с сбрасывали запрос, пока слот занят долгим префиллом.
        # --jinja: tool calls по шаблону модели (в этой сборке включён по умолчанию) — нужен pi на 8082.
        # --alias local-llm: id модели в /v1/models совпадает с конфигами opencode и pi.
        nohup "''${llama_server}" -m "''${model_path}" --host "''${HOST}" --port "''${LLAMA_PORT}" --ctx-size 32768 --threads 4 --threads-batch 8 --batch-size 512 --ubatch-size 256 --flash-attn auto --timeout 3600 --jinja --alias local-llm < /dev/null >>"''${LOG_FILE}" 2>&1 &
        local pid=''$!
        echo "''${pid}" >"''${LLAMA_PID_FILE}"

        for i in $(seq 1 ''${timeout}); do
            if curl -sf "http://''${HOST}:''${LLAMA_PORT}/health" >/dev/null 2>&1; then
                echo "Готово. API: http://''${HOST}:''${PROXY_PORT}/v1"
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
        # Останавливаем llama-server
        if [[ -f "''${LLAMA_PID_FILE}" ]] && kill -0 "$(cat "''${LLAMA_PID_FILE}")" 2>/dev/null; then
            kill "$(cat "''${LLAMA_PID_FILE}")"
            # Ждём, пока порт освободится
            if wait_port_free "''${LLAMA_PORT}"; then
                rm -f "''${LLAMA_PID_FILE}"
                echo "Остановлен."
            else
                echo "Предупреждение: порт ''${LLAMA_PORT} всё ещё занят после остановки." >&2
                rm -f "''${LLAMA_PID_FILE}"
            fi
        else
            # На случай, если PID файл есть, но процесс мёртв — чистим и проверяем порт
            if [[ -f "''${LLAMA_PID_FILE}" ]]; then
                rm -f "''${LLAMA_PID_FILE}"
            fi
            if wait_port_free "''${LLAMA_PORT}"; then
                echo "Сервер не запущен (порт свободен)."
            else
                echo "Порт ''${LLAMA_PORT} занят, но PID файла нет. Попытка убить процесс на порту..."
                "''${fuser_cmd}" -k "''${LLAMA_PORT}/tcp" 2>/dev/null || true
                wait_port_free "''${LLAMA_PORT}" && echo "Порт освобождён." || echo "Не удалось освободить порт." >&2
            fi
        fi
    }

    status_server() {
        local running=false
        if [[ -f "''${LLAMA_PID_FILE}" ]] && kill -0 "$(cat "''${LLAMA_PID_FILE}")" 2>/dev/null; then
            echo "llama-server: запущен (PID: $(cat "''${LLAMA_PID_FILE}"), порт ''${LLAMA_PORT})"
            running=true
        else
            echo "llama-server: остановлен"
        fi
        if "''${ss_cmd}" -ltn "sport = :''${PROXY_PORT}" 2>/dev/null | grep -q ":''${PROXY_PORT}"; then
            echo "proxy: запущен (порт ''${PROXY_PORT})"
        else
            echo "proxy: остановлен"
        fi
        if [[ "''${running}" == "true" ]]; then
            curl -sf "http://''${HOST}:''${PROXY_PORT}/health" 2>/dev/null | ${pkgs.jq}/bin/jq . 2>/dev/null || echo "Health endpoint недоступен"
        fi
    }

    # Одна строка о текущем префилле (чтении промпта моделью) из лога llama.
    # Строки ищем только после последнего старта сервера: лог дописывается, а не чистится.
    # После старта генерации новые строки prompt processing не появляются — процент замирает.
    progress_server() {
        local line start
        start=$("${pkgs.gnugrep}/bin/grep" -n 'server is listening' "''${LOG_FILE}" 2>/dev/null | tail -1 | cut -d: -f1)
        line=$(tail -n +"''${start:-1}" "''${LOG_FILE}" 2>/dev/null | "${pkgs.gnugrep}/bin/grep" 'prompt processing' | tail -1)
        if [[ -z "''${line}" ]]; then
            echo "Активного префилла нет."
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
  fast         Запустить Qwen2.5-1.5B (fast, 1.1 GiB, ~5 ток/с)
  balanced     Запустить Qwen3-4B (balanced, 2.4 GiB, ~2 ток/с)
  smart        Запустить Qwen3-8B (smart, 4.7 GiB, ~1 ток/с)
  q3-balanced  Запустить Qwen3-4B-Q3_K_M (q3 balanced, 2.0 GiB, ~1.5 ток/с)
  stop         Остановить сервер
  status       Показать статус
  progress     Показать префилл текущего запроса
  bench        Замерить скорость (опционально: путь к модели)

Примеры:
  local-llm fast
  local-llm smart
  watch -n2 local-llm progress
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
    home.packages = [ llama-cpp local-llm strip-tools-proxy ];

    # Прокси живёт постоянно и не зависит от модели: модель на 8082 поднимает local-llm.
    # Модельные user-сервисы не нужны — local-llm сам управляет единственным сервером на 8082.
    systemd.user.services.llama-proxy = {
      Unit = {
        Description = "Strip-tools proxy for llama.cpp (port 8080 -> 8082)";
        After = [ "network.target" ];
      };
      Service = {
        ExecStart = "${strip-tools-proxy}/bin/strip-tools-proxy";
        StandardInput = "null";
        Restart = "always";
        RestartSec = 5;
        MemoryMax = "512M";
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}