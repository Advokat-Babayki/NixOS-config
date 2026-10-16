#!/usr/bin/env bash
# Подтяжка версии opencode v2: спрашивает у разработчиков номер последней
# и сверяет с pin.json рядом. Без флагов только показывает,
# с --apply меняет pin.json. Дальше обычные rebuild и проверки.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PIN="$DIR/pin.json"

LATEST_VER="$(curl -fsSL https://opencode.ai/update/api/latest/cli/npm | jq -r .version)"
CURRENT_VER="$(jq -r .version "$PIN")"

echo "в репо: $CURRENT_VER, у разработчиков: $LATEST_VER"
if [ "$LATEST_VER" = "$CURRENT_VER" ]; then
  echo "уже последняя, делать нечего"
  exit 0
fi

URL="https://registry.npmjs.org/@opencode/cli-linux-x64/-/cli-linux-x64-$LATEST_VER.tgz"
HASH="$(nix store prefetch-file --json "$URL" | jq -r .hash)"
echo "новый хеш: $HASH"

if [ "${1:-}" = "--apply" ]; then
  jq -n --arg version "$LATEST_VER" --arg hash "$HASH" '{version: $version, hash: $hash}' > "$PIN"
  echo "pin.json обновлён, дальше rebuild и проверки"
else
  echo "запуск с --apply запишет это в pin.json"
fi
