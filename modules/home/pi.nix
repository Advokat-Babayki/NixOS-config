# Pi: минимальный агент для локальной модели.
#
# Системный промпт pi — около 300 токенов, у opencode только глобальные
# инструкции с плагинами ~6.6k. Локальной модели на CPU дешевле префилл.
#
# Сервер — тот же llama-server, что у opencode, на 127.0.0.1:8080.
# strip-tools-proxy больше нет: llama-server сам разбирает tool calls
# через --jinja (проверено на Qwen3 и Nanbeige).
#
# Версия pi из nixpkgs-unstable (1.0.4): в стабильном 26.05 — 0.75.4.
# 1.7.0 в закреплённой ревизии unstable ещё нет; поднять после
# обновления nixpkgs-unstable, когда сеть позволит.
#
# Общего ~/.pi/agent/AGENTS.md нет намеренно: иначе вернётся тот же
# большой промпт.

{ pkgs, nixpkgs-unstable, ... }:

let
  pi = nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.pi-coding-agent;
in
{
  home.packages = [ pi ];

  home.file.".pi/agent/models.json".text = builtins.toJSON {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    providers = {
      # Имена как в opencode: провайдер llama-local, модель local-llm.
      llama-local = {
        name = "Local llama.cpp";
        baseUrl = "http://127.0.0.1:8080/v1";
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
