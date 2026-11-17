#!/usr/bin/env bash
# Подтяжка версии browse: спрашивает у npm номер последней и сверяет
# с pin.json рядом. Без флагов только показывает,
# с --apply меняет pin.json. Дальше обычные rebuild и проверки.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PIN="$DIR/pin.json"

LATEST_VER="$(curl -fsSL https://registry.npmjs.org/@opencode%2fbrowse-linux-x64/latest | jq -r .version)"
CURRENT_VER="$(jq -r .version "$PIN")"

echo "в репо: $CURRENT_VER, у разработчиков: $LATEST_VER"
if [ "$LATEST_VER" = "$CURRENT_VER" ]; then
  echo "уже последняя, делать нечего"
  exit 0
fi

URL="https://registry.npmjs.org/@opencode/browse-linux-x64/-/browse-linux-x64-$LATEST_VER.tgz"
HASH="$(nix store prefetch-file --json "$URL" | jq -r .hash)"
echo "новый хеш: $HASH"

if [ "${1:-}" = "--apply" ]; then
  jq -n --arg version "$LATEST_VER" --arg hash "$HASH" '{version: $version, hash: $hash}' > "$PIN"
  echo "pin.json обновлён, дальше rebuild и проверки"
else
  echo "запуск с --apply запишет это в pin.json"
fi
