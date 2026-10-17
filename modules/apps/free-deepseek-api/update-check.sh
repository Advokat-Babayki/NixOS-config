#!/usr/bin/env bash
# Подтяжка версии FreeDeepseekAPI: спрашивает у GitHub последний коммит main,
# берёт version из его package.json и сверяет с pin.json рядом. Без флагов
# только показывает, с --apply меняет pin.json. Дальше обычные rebuild и проверки.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PIN="$DIR/pin.json"

REV="$(curl -fsSL https://api.github.com/repos/ForgetMeAI/FreeDeepseekAPI/commits/main | jq -r .sha)"
VER="$(curl -fsSL "https://raw.githubusercontent.com/ForgetMeAI/FreeDeepseekAPI/$REV/package.json" | jq -r .version)"
CURRENT_REV="$(jq -r .rev "$PIN")"

echo "в репо: $CURRENT_REV, у разработчиков: $REV (version $VER)"
if [ "$REV" = "$CURRENT_REV" ]; then
  echo "уже последний, делать нечего"
  exit 0
fi

HASH="$(nix store prefetch-file --unpack --json "https://github.com/ForgetMeAI/FreeDeepseekAPI/archive/$REV.tar.gz" | jq -r .hash)"
echo "новый хеш: $HASH"

if [ "${1:-}" = "--apply" ]; then
  jq -n --arg version "$VER" --arg rev "$REV" --arg hash "$HASH" \
    '{version: $version, rev: $rev, hash: $hash}' > "$PIN"
  echo "pin.json обновлён, дальше rebuild и проверки"
else
  echo "запуск с --apply запишет это в pin.json"
fi
