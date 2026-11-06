# FreeDeepseekAPI: локальный OpenAI-совместимый прокси к веб-чату DeepSeek.
#
# Пакет упаковывает исходники с GitHub по пину (pin.json рядом, схема как
# у opencode): runtime-зависимостей в package.json нет, поэтому сборки нет —
# только копирование и обёртки с зафиксированными путями к node и Chromium.
#
# Логин DeepSeek и Chrome-профиль логина живут вне store: обёртки по
# умолчанию кладут их в $HOME/.config и $HOME/.cache, любая из переменных
# переопределяется окружением (полный список — .env.example в исходниках).
#
# Обёртки:
#   free-deepseek-api        — сервер (127.0.0.1:9655 по умолчанию)
#   free-deepseek-api-auth   — интерактивный вход в DeepSeek через Chromium
#   free-deepseek-api-doctor — диагностика (auth-файл, endpoints DeepSeek)
#
# Подтяжка новой версии: update-check.sh рядом (без флагов показывает,
# с --apply пишет pin.json).

{
  lib,
  stdenv,
  fetchFromGitHub,
  makeWrapper,
  nodejs,
  chromium,
}:

let
  pin = builtins.fromJSON (builtins.readFile ./pin.json);
in
stdenv.mkDerivation (finalAttrs: {
  pname = "free-deepseek-api";
  version = pin.version;

  src = fetchFromGitHub {
    owner = "ForgetMeAI";
    repo = "FreeDeepseekAPI";
    rev = pin.rev;
    hash = pin.hash;
  };

  # Два внутренних ремонта битой tool-call разметки вместо одного и захват
  # сырого текста падений: клиентский retry ждёт 30 с, внутренний — секунды.
  # Второй патч: DeepSeek шлёт обёртку `<｜｜DSML｜｜ calls>`, парсер знал
  # только `tool_calls`.
  # Третий: голый `</｜｜DSML｜｜>` вместо `</invoke>` и JSON-конверт,
  # у которого потеряна только внешняя `}` (строки и массивы закрыты).
  # Четвёртый: плоский `<｜tool_call>` с `<｜parameter name="name">` и
  # `<｜parameter name="arguments">` — без `DSML`, с одной чертой и в
  # единственном числе. Раньше такой ответ уходил клиенту текстом, и агент
  # молча останавливался.
  # Пятый: тот же `arguments`-конверт, но внутри `<invoke name="...">`.
  # Плоский путь его разворачивал, а invoke-путь отдавал клиенту
  # `{"arguments":{...}}`; OpenCode отбрасывал неизвестный ключ и падал с
  # «Missing key: command» / «Arguments provided: {}».
  # Шестой: протухший токен приходит как HTTP 200 с `{"code":40003}`, поэтому
  # аккаунт не уходил в cooldown и failover не срабатывал — все запросы
  # падали на мёртвом аккаунте. Теперь это 401 с переключением на живой.
  patches = [
    ./tool-call-repairs.patch
    ./dsml-calls-alias.patch
    ./dsml-bare-close-and-truncated-json.patch
    ./dsml-flat-tool-call.patch
    ./dsml-invoke-arguments-unwrap.patch
    ./invalid-token-failover.patch
  ];

  nativeBuildInputs = [ makeWrapper ];

  # Чистый JS: собирать нечего.
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/free-deepseek-api $out/bin
    cp -r ./. $out/share/free-deepseek-api/

    # Сервер читает свои файлы относительно __dirname, поэтому копия
    # в store (только для чтения) безопасна.
    makeWrapper ${nodejs}/bin/node $out/bin/free-deepseek-api \
      --add-flags $out/share/free-deepseek-api/server.js

    # Логин: CHROME_PATH — Chromium из nix; профиль браузера и файл сессии —
    # в каталоги пользователя. Значения по умолчанию, окружение сильнее.
    cat > $out/bin/free-deepseek-api-auth <<'WRAPPER'
    #!${stdenv.shell}
    export CHROME_PATH="''${CHROME_PATH:-${chromium}/bin/chromium}"
    export DEEPSEEK_CHROME_PROFILE="''${DEEPSEEK_CHROME_PROFILE:-''${HOME}/.cache/free-deepseek-api/chrome-profile}"
    export DEEPSEEK_AUTH_PATH="''${DEEPSEEK_AUTH_PATH:-''${HOME}/.config/free-deepseek-api/deepseek-auth.json}"
    exec ${nodejs}/bin/node ${placeholder "out"}/share/free-deepseek-api/scripts/auth.js "$@"
    WRAPPER
    chmod +x $out/bin/free-deepseek-api-auth

    # Диагностика смотрит на тот же auth-файл; --offline отключает сеть.
    cat > $out/bin/free-deepseek-api-doctor <<'WRAPPER'
    #!${stdenv.shell}
    export DEEPSEEK_AUTH_PATH="''${DEEPSEEK_AUTH_PATH:-''${HOME}/.config/free-deepseek-api/deepseek-auth.json}"
    exec ${nodejs}/bin/node ${placeholder "out"}/share/free-deepseek-api/scripts/doctor.js "$@"
    WRAPPER
    chmod +x $out/bin/free-deepseek-api-doctor

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    # Синтаксис под нашим Node и работоспособность обёртки логина
    # (--status ничего не меняет и выходит 0).
    ${nodejs}/bin/node --check $out/share/free-deepseek-api/server.js
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"
    $out/bin/free-deepseek-api-auth --status >/dev/null
    ${nodejs}/bin/node --test $out/share/free-deepseek-api/tests/*.test.js
  '';

  meta = with lib; {
    description = "Локальный OpenAI-совместимый прокси к веб-чату DeepSeek";
    homepage = "https://github.com/ForgetMeAI/FreeDeepseekAPI";
    license = licenses.mit;
    mainProgram = "free-deepseek-api";
    platforms = [ "x86_64-linux" ];
  };
})
