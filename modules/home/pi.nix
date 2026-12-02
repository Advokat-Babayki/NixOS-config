# Pi: минимальный агент для локальной модели.
#
# Системный промпт pi — около 300 токенов, у opencode только глобальные
# инструкции с плагинами ~6.6k. Локальной модели на CPU дешевле префилл.
#
# Модель — тот же llama-server, что у opencode, но pi ходит напрямую
# на 8082: прокси 8080 вырезает tools, а без инструментов pi бесполезен.
# Поэтому в llama-server включён --jinja (modules/apps/llama-cpp).
#
# Версия из nixpkgs 26.05 (0.75.4). Общего ~/.pi/agent/AGENTS.md нет
# намеренно: иначе вернётся тот же большой промпт.

{ pkgs, ... }:

{
  home.packages = [ pkgs.pi-coding-agent ];

  home.file.".pi/agent/models.json".text = builtins.toJSON {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    providers = {
      # Имена как в opencode: провайдер llama-local, модель local-llm.
      llama-local = {
        name = "Local llama.cpp";
        baseUrl = "http://127.0.0.1:8082/v1";
        api = "openai-completions";
        apiKey = "local";
        # llama.cpp не знает роль developer и reasoning_effort.
        compat = {
          supportsDeveloperRole = false;
          supportsReasoningEffort = false;
        };
        models = [
          {
            id = "local-llm";
            name = "Local LLM (auto)";
            # Совпадает с --ctx-size в local-llm.
            contextWindow = 32768;
            maxTokens = 8192;
          }
        ];
      };
    };
  };
}
