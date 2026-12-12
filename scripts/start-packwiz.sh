#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "[packwiz] usage: start-packwiz.sh <pack-url|@url-file> <command...>" >&2
  exit 2
fi

SRC="$1"
shift

if [[ "$SRC" == @* ]]; then
  URL_FILE="${SRC#@}"
  if [ ! -r "$URL_FILE" ]; then
    echo "[packwiz] missing url file: $URL_FILE" >&2
    exit 1
  fi
  PACK_URL="$(head -n 1 "$URL_FILE" | tr -d '\r\n ')"
else
  PACK_URL="$SRC"
fi

if [ -z "$PACK_URL" ]; then
  echo "[packwiz] empty pack URL" >&2
  exit 1
fi

mkdir -p logs
LOG="logs/packwiz-last.log"

{
  echo "[packwiz] $(date -u +%Y-%m-%dT%H:%M:%SZ) syncing server mods from ${PACK_URL}"
  java -jar packwiz-installer-bootstrap.jar -g --bootstrap-no-update -s server "${PACK_URL}"
  echo "[packwiz] sync complete, starting Minecraft"
} 2>&1 | tee "$LOG"

exec "$@"
