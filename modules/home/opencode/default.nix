# opencode: глобальные инструкции и конфиг.
#
# AGENTS.md — глобальный промпт opencode (TODO-дисциплина + стиль
# общения). Без него правила не действуют в других проектах: opencode
# читает ~/.config/opencode/AGENTS.md при старте в любом каталоге.
#
# Файл ставится через xdg.configFile, то есть симлинком в /nix/store.
# Промпт opencode только читает, поэтому это безопасно: правки удобнее
# вносить здесь, в assets/AGENTS.md, и делать rebuild.
#
# ВАЖНО: сам AGENTS.md запрещает упоминание этого образа в файлах репозитория,
# поэтому здесь только ссылка на файл, без цитат и пересказа.
#
# Провайдер free-deepseek — локальный прокси FreeDeepseekAPI
# (modules/apps/free-deepseek-api). Ключ-заглушка: прокси слушает только
# 127.0.0.1 и без PROXY_API_KEY авторизацию не проверяет.
#
# Плагины из plugins/ грузятся сами (схема v2):
#   free-deepseek-sessions.js — каждому сеансу opencode свой чат
#                               в веб-чате DeepSeek;
#   thought-stats.js          — расход размышлений («N words · ~M tokens»)
#                               в заголовке блока «Thought»;
#   deepseek-peak/            — плашка «DEEPSEEK PEAK» с обратным отсчётом
#                               в окна пиковых цен DeepSeek (пн-пт 01:00-04:00
#                               и 06:00-10:00 UTC — на Go токены стоят вдвое);
#   git-autocommit/           — в конце хода коммитит файлы, которые агент
#                               изменил за ход; сообщение пишет модель сессии
#                               по диффу. Выключается на репозиторий:
#                               `git config opencode.autocommit false`.
#
# message-edit идёт не из plugins/, а из assets/ через plugins в
# opencode.json: из авто-папки серверная часть не подхватилась
# (в логе reload нет loading plugin), из store-пути грузится.
#
# Плагин ponytail (@dietrichgebert/ponytail) идёт из Nix-сборки
# (modules/home/opencode/plugins/ponytail/): подмешивает в системный
# промпт правила «пиши только необходимое» и добавляет команды
# /ponytail, /ponytail-review, /ponytail-audit и остальные. Уровень
# (lite/full/ultra/off) хранится в ~/.config/opencode/.ponytail-active.
#
# Плагин памяти opencode-mem идёт не из plugins/, а из Nix-сборки
# (modules/home/opencode/plugins/opencode-mem/) и подключается абсолютным
# путём в plugins ниже: opencode грузит каталог по корневому index.js.

{
  lib,
  config,
  pkgs,
  ...
}:
let
  # v2 в nixpkgs нет (там только v1), поэтому готовая сборка
  # разработчиков с закреплённой версией (package.nix + pin.json).
  opencode-v2 = pkgs.callPackage ./package.nix { };

  # Плагин памяти: npm-пакет, собранный в /nix/store с готовым dist/.
  # Версия и порядок обновления — plugins/opencode-mem/default.nix.
  opencode-mem = pkgs.callPackage ./plugins/opencode-mem { };

  # Плагин ponytail: npm-тарбайл без зависимостей, только распаковка.
  # Точка входа — каталог .opencode/plugins (в нём index.js).
  ponytail = pkgs.callPackage ./plugins/ponytail { };

  # wordcraft-cli для MCP-сервера: тот же пин, что в systemPackages
  # (modules/apps/wordcraft), поэтому путь к бинарю известен на сборке
  # и не зависит от PATH сеанса.
  wordcraft = pkgs.callPackage ../../apps/wordcraft/package.nix { };

  # Серверная часть browse (расширение Chrome для агентов): тот же пин,
  # что в home.packages ниже, поэтому путь к бинарю известен на сборке.
  # В терминале нужен для `browse pair` (код пайринга в расширение).
  browse = pkgs.callPackage ./browse/package.nix { };

  # Озвучка ответов. Стоковый пакет тянет torch через withTrain
  # (closure 2.6 ГиБ); без train/http/alignment — 839 МиБ, torch нет.
  piper = pkgs.piper-tts.override {
    withTrain = false;
    withHTTP = false;
    withAlignment = false;
  };

  # Piper ищет конфиг только рядом с моделью (<model>.onnx.json),
  # ключ -c он разбирает, но не использует. Проверено запуском.
  piperVoice = pkgs.runCommand "piper-voice-ru-irina-medium" { } ''
    mkdir -p $out
    cp ${pkgs.fetchurl {
      url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/ru/ru_RU/irina/medium/ru_RU-irina-medium.onnx";
      hash = "sha256-j/OCEtI9owC743BcZF5uW5R18L/eAVWOsXgT4irKqqo=";
    }} $out/ru_RU-irina-medium.onnx
    cp ${pkgs.fetchurl {
      url = "https://huggingface.co/rhasspy/piper-voices/resolve/main/ru/ru_RU/irina/medium/ru_RU-irina-medium.onnx.json";
      hash = "sha256-wuwouzjitZ6TuVmz5ANIwa/rvScvMP7V1BIF0I6Yqdc=";
    }} $out/ru_RU-irina-medium.onnx.json
  '';

  # Пути к бинарям фиксируются на сборке: окно opencode может быть
  # запущено не из login-shell, и PATH сеанса не гарантирован.
  speak = pkgs.writeShellApplication {
    name = "opencode-speak";
    text = ''
      export PIPER=${piper}/bin/piper
      export PW_PLAY=${pkgs.pipewire}/bin/pw-play
      export VOICE=${piperVoice}/ru_RU-irina-medium.onnx
      exec ${pkgs.python3}/bin/python3 ${./assets/tts/speak.py} "$@"
    '';
  };

  ttsPlugin = pkgs.runCommand "opencode-tts-plugin" { } ''
    mkdir -p $out
    cp ${./assets/tts/index.js} $out/index.js
    cp ${./assets/tts/package.json} $out/package.json
    cp ${pkgs.writeText "tui.tsx" (
      lib.replaceStrings
      [ "@speak@" ]
      [ "${speak}/bin/opencode-speak" ]
      (builtins.readFile ./assets/tts/tui.tsx)
    )} $out/tui.tsx
  '';

  # Модель веб-чата DeepSeek для каталога opencode. Прокси держит промпт
  # до 1.2M символов (DEEPSEEK_MAX_PROMPT_CHARS). 256k контекста проверено
  # 2026-10-23 на тестовом инстансе: compaction срабатывает на ~0.83M
  # символов и проходит через прокси без обрезки. Output — оценка.
  # compatibility.reasoningField: прокси отдаёт цепочку размышления
  # отдельным полем reasoning_content.
  webModel =
    {
      name,
      image ? false,
      reasoning ? false,
    }:
    {
      inherit name;
      capabilities = {
        tools = true;
        input = [ "text" ] ++ lib.optional image "image";
        output = [ "text" ];
      };
      compatibility = lib.optionalAttrs reasoning {
        reasoningField = "reasoning_content";
      };
      limit = {
        context = 256000;
        output = 8192;
      };
    };
in
{
  xdg.configFile."opencode/AGENTS.md".source = ./assets/AGENTS.md;

  # Версии ставит nix, поэтому встроенные обновления выключены.
  xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    update = "disable";
    # Заголовки сессий генерирует веб-модель: локальная на 6k-промпте
    # занимает минуты и конкурирует с основным запросом за CPU.
    small_model = "free-deepseek/deepseek-chat";
    # Авто-компакция выключена: opencode считает в оценку контекста все определения
    # инструментов (browse 26 + wordcraft 18 + встроенные), хотя локальной модели они
    # не отправляются — прокси на 8080 вырезает "tools". Оценка перебивает потолок
    # даже на пустой сессии, и компакция (несколько минут на CPU) стартует на «привет».
    compaction = { auto = false; };
    plugins = [
      "${opencode-mem}/lib/node_modules/opencode-mem"
      "${ponytail}/.opencode/plugins"
      "${ttsPlugin}"
      "${./assets/message-edit}"
    ];
    # WordCraft MCP: правка .docx командами (wordcraft-cli mcp, stdio).
    # CLI принимает только один корень, поэтому корень — домашняя папка:
    # так доступны и Курсовая, и Рабочий стол.
    mcp.servers.wordcraft = {
      type = "local";
      command = [
        "${wordcraft}/bin/wordcraft-cli"
        "mcp"
        "--automation-read-root"
        "${config.home.homeDirectory}"
        "--automation-write-root"
        "${config.home.homeDirectory}"
      ];
    };
    # Browse MCP: вкладки настоящего Chrome (browse mcp, stdio). Relay
    # поднимается сам на 127.0.0.1:19988; расширение парнится с ним
    # кодом из `browse pair`. Relay видит по имени клиента, что это
    # opencode, и отдаёт plain tools (navigate, snapshot, click...).
    # Версии ставит nix, поэтому встроенное обновление не ставит новую
    # версию, только сообщает агенту о ней.
    mcp.servers.browse = {
      type = "local";
      command = [ "${browse}/bin/browse" "mcp" ];
      environment.OPENCODE_BROWSER_AUTO_UPDATE = "notify";
    };
    providers = {
      free-deepseek = {
        name = "DeepSeek Web (FreeDeepseekAPI)";
        package = "@opencode/ai/providers/openai-compatible";
        settings = {
          baseURL = "http://127.0.0.1:9655/v1";
          apiKey = "free-deepseek-local";
        };
        models = {
          "deepseek-chat" = webModel { name = "DeepSeek Chat (web)"; };
          "deepseek-reasoner" = webModel {
            name = "DeepSeek Reasoner (web)";
            reasoning = true;
          };
          "deepseek-chat-search" = webModel { name = "DeepSeek Chat Search (web)"; };
          "deepseek-reasoner-search" = webModel {
            name = "DeepSeek Reasoner Search (web)";
            reasoning = true;
          };
          "deepseek-vision" = webModel {
            name = "DeepSeek Vision (web)";
            image = true;
          };
        };
      };

      # Local llama.cpp server (любая модель на 127.0.0.1:8080/v1)
      llama-local = {
        name = "Local llama.cpp";
        package = "@opencode/ai/providers/openai-compatible";
        settings = {
          baseURL = "http://127.0.0.1:8080/v1";
          apiKey = "local";
          # Первый префилл 6k-промпта через Vega 10 идёт ~2 мин (замер: 55-64 ток/с);
          # дефолтный headerTimeout (5 мин) оставлен с запасом на холодный старт 9B.
          headerTimeout = 1800000;
        };
        models = {
          # Единый универсальный эндпоинт — модель подставляется сервером (та, что сейчас загружена)
          # tools = false: llama-server tool calls умеет (проверено --jinja на Qwen3),
          # но локальный OpenCode с промптом ~6.6k здесь не основной сценарий — агент в pi.
          "local-llm" = {
            name = "Local LLM (auto)";
            capabilities = { tools = false; input = [ "text" ]; output = [ "text" ]; };
            # 32768 — ctx llama-server; 8192 не вмещал системный промпт opencode (~6.6k), и авто-компакция
            # срабатывала на первом же сообщении (потолок 7373 после 10% резерва).
            limit = { context = 32768; output = 8192; };
          };
        };
      };
    };
  };

  # Локальные плагины грузятся сами из этой папки (схема v2).
  xdg.configFile."opencode/plugins/free-deepseek-sessions.js".source =
    ./assets/plugins/free-deepseek-sessions.js;
  xdg.configFile."opencode/plugins/thought-stats.js".source =
    ./assets/plugins/thought-stats.js;
  # Каталог, а не файл: у TUI-плагина два входа (index.js + tui.tsx),
  # opencode грузит его как пакет через package.json exports.
  xdg.configFile."opencode/plugins/deepseek-peak" = {
    source = ./assets/deepseek-peak;
    recursive = true;
  };
  # Каталог: сам плагин + git-часть + самопроверка (commit.test.js).
  # Выключен в этом репозитории через `git config opencode.autocommit false`.
  xdg.configFile."opencode/plugins/git-autocommit" = {
    source = ./assets/plugins/git-autocommit;
    recursive = true;
  };

  home.packages = [
    opencode-v2
    # browse в PATH: `browse pair` (пайринг расширения) и `browse status`.
    browse
    speak
  ];
}
