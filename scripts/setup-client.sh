#!/usr/bin/env bash
set -euo pipefail

readonly DEFAULT_PACK_URL="https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/pack.toml"

readonly BOOTSTRAP_JAR="packwiz-installer-bootstrap.jar"
readonly BOOTSTRAP_URL="https://github.com/packwiz/packwiz-installer-bootstrap/releases/download/v0.0.3/packwiz-installer-bootstrap.jar"
readonly BOOTSTRAP_SHA256="a8fbb24dc604278e97f4688e82d3d91a318b98efc08d5dbfcbcbcab6443d116c"

readonly INSTALLER_JAR="packwiz-installer.jar"
readonly INSTALLER_URL="https://github.com/packwiz/packwiz-installer/releases/download/v0.5.14/packwiz-installer.jar"
readonly INSTALLER_SHA256="c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598"

CURRENT_TMP=""
cleanup() {
  if [ -n "${CURRENT_TMP:-}" ] && [ -e "$CURRENT_TMP" ]; then
    rm -f "$CURRENT_TMP"
  fi
}
trap cleanup EXIT INT TERM

usage() {
  cat >&2 <<EOF
Usage: $(basename "$0") --dir <instance-dir> [options]

Downloads and SHA-256 verifies the pinned packwiz installer jars into a
Minecraft client instance directory, runs an initial client mod sync, and
prints the exact Pre-launch hook command for Modrinth App and Prism Launcher.

Required:
  --dir <instance-dir>   Path to the Minecraft instance directory.
                         Typical Modrinth App paths:
                           Linux: ~/.local/share/ModrinthApp/profiles/<name>
                           macOS: ~/Library/Application Support/ModrinthApp/profiles/<name>

Options:
  --pack-url <url>       Packwiz pack.toml URL (must start with https:// or http://)
                         Default: ${DEFAULT_PACK_URL}
  --java <path>          Explicit path to the java binary to use
  --skip-sync            Install/verify jars and print hooks without running sync
  -h, --help             Show this help message
EOF
}

INSTANCE_DIR=""
PACK_URL="$DEFAULT_PACK_URL"
JAVA_OVERRIDE=""
SKIP_SYNC=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --dir)
      if [ "$#" -lt 2 ]; then
        echo "[setup-client] error: --dir requires a path argument" >&2
        usage
        exit 2
      fi
      INSTANCE_DIR="$2"
      shift 2
      ;;
    --pack-url)
      if [ "$#" -lt 2 ]; then
        echo "[setup-client] error: --pack-url requires a URL argument" >&2
        usage
        exit 2
      fi
      PACK_URL="$2"
      shift 2
      ;;
    --java)
      if [ "$#" -lt 2 ]; then
        echo "[setup-client] error: --java requires a path argument" >&2
        usage
        exit 2
      fi
      JAVA_OVERRIDE="$2"
      shift 2
      ;;
    --skip-sync)
      SKIP_SYNC=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[setup-client] error: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

if [ -z "$INSTANCE_DIR" ]; then
  echo "[setup-client] error: --dir <instance-dir> is required" >&2
  usage
  exit 2
fi

if [ ! -d "$INSTANCE_DIR" ]; then
  echo "[setup-client] error: instance directory does not exist: $INSTANCE_DIR" >&2
  exit 1
fi
INSTANCE_DIR="$(cd "$INSTANCE_DIR" && pwd)"

case "$PACK_URL" in
  https://[!/?#]*|http://[!/?#]*) ;;
  *)
    echo "[setup-client] error: --pack-url must be an https:// or http:// URL with a hostname (got: $PACK_URL)" >&2
    exit 2
    ;;
esac

case "$PACK_URL" in
  *[[:space:]]*)
    echo "[setup-client] error: --pack-url must not contain whitespace" >&2
    exit 2
    ;;
esac

sha256_file() {
  local file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{print $1}' | tr '[:upper:]' '[:lower:]'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}' | tr '[:upper:]' '[:lower:]'
  else
    echo "[setup-client] error: neither sha256sum nor shasum is installed" >&2
    return 1
  fi
}

download_file() {
  local url="$1"
  local dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --proto '=https' --tlsv1.2 -o "$dest" "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$dest" "$url"
  else
    echo "[setup-client] error: neither curl nor wget is installed" >&2
    return 1
  fi
}

ensure_verified_jar() {
  local jar_name="$1"
  local url="$2"
  local expected_sha="$3"
  local target="${INSTANCE_DIR}/${jar_name}"
  local actual_sha=""

  if [ -f "$target" ]; then
    actual_sha="$(sha256_file "$target")"
    if [ "$actual_sha" = "$expected_sha" ]; then
      echo "[setup-client] verified existing ${jar_name} (SHA-256 matches)"
      return 0
    fi
    echo "[setup-client] existing ${jar_name} hash differs (${actual_sha}); re-downloading pinned version"
  fi

  CURRENT_TMP="$(mktemp "${INSTANCE_DIR}/.${jar_name}.tmp.XXXXXX")"
  echo "[setup-client] downloading ${jar_name}..."
  if ! download_file "$url" "$CURRENT_TMP"; then
    rm -f "$CURRENT_TMP"
    CURRENT_TMP=""
    echo "[setup-client] error: failed to download ${jar_name} from ${url}" >&2
    return 1
  fi

  actual_sha="$(sha256_file "$CURRENT_TMP")"
  if [ "$actual_sha" != "$expected_sha" ]; then
    rm -f "$CURRENT_TMP"
    CURRENT_TMP=""
    echo "[setup-client] error: SHA-256 mismatch for ${jar_name}" >&2
    echo "  expected: ${expected_sha}" >&2
    echo "  actual:   ${actual_sha}" >&2
    return 1
  fi

  chmod 0644 "$CURRENT_TMP"
  mv -f "$CURRENT_TMP" "$target"
  CURRENT_TMP=""
  echo "[setup-client] installed verified ${jar_name}"
}

resolve_abs_file() {
  local p="$1"
  local dir base
  dir="$(cd "$(dirname "$p")" && pwd)"
  base="$(basename "$p")"
  printf '%s/%s\n' "$dir" "$base"
}

pick_newest_executable() {
  local cand
  while IFS= read -r cand; do
    if [ -n "$cand" ] && [ -f "$cand" ] && [ -x "$cand" ]; then
      resolve_abs_file "$cand"
      return 0
    fi
  done
  return 1
}

find_java() {
  if [ -n "$JAVA_OVERRIDE" ]; then
    local resolved=""
    case "$JAVA_OVERRIDE" in
      */*)
        if [ -f "$JAVA_OVERRIDE" ] && [ -x "$JAVA_OVERRIDE" ]; then
          resolved="$(resolve_abs_file "$JAVA_OVERRIDE")"
        fi
        ;;
      *)
        if resolved="$(command -v "$JAVA_OVERRIDE" 2>/dev/null)"; then
          if [ -f "$resolved" ] && [ -x "$resolved" ]; then
            resolved="$(resolve_abs_file "$resolved")"
          else
            resolved=""
          fi
        fi
        ;;
    esac
    if [ -z "$resolved" ]; then
      echo "[setup-client] error: --java binary not found or not executable: $JAVA_OVERRIDE" >&2
      return 1
    fi
    printf '%s\n' "$resolved"
    return 0
  fi

  local bases=(
    "${HOME}/.local/share/ModrinthApp/meta/java_versions"
    "${HOME}/Library/Application Support/ModrinthApp/meta/java_versions"
  )
  local base cand found=""

  # Pass 1: prefer Modrinth App's bundled Java 21
  for base in "${bases[@]}"; do
    [ -d "$base" ] || continue
    found="$(
      {
        for cand in \
          "$base"/*/zulu-21.jre/Contents/Home/bin/java \
          "$base"/*21*/zulu-*.jre/Contents/Home/bin/java \
          "$base"/*21*/Contents/Home/bin/java \
          "$base"/*21*/bin/java; do
          [ -f "$cand" ] && [ -x "$cand" ] && printf '%s\n' "$cand"
        done
      } | LC_ALL=C sort -r | pick_newest_executable || true
    )"
    if [ -n "$found" ]; then
      printf '%s\n' "$found"
      return 0
    fi
  done

  # Pass 2: any other Modrinth App bundled Java
  for base in "${bases[@]}"; do
    [ -d "$base" ] || continue
    found="$(
      {
        for cand in \
          "$base"/*/zulu-*.jre/Contents/Home/bin/java \
          "$base"/*/Contents/Home/bin/java \
          "$base"/*/bin/java; do
          [ -f "$cand" ] && [ -x "$cand" ] && printf '%s\n' "$cand"
        done
      } | LC_ALL=C sort -r | pick_newest_executable || true
    )"
    if [ -n "$found" ]; then
      printf '%s\n' "$found"
      return 0
    fi
  done

  # Pass 3: system java on PATH
  if found="$(command -v java 2>/dev/null)"; then
    if [ -f "$found" ] && [ -x "$found" ]; then
      resolve_abs_file "$found"
      return 0
    fi
  fi

  echo "[setup-client] error: could not find a Java binary." >&2
  echo "  Launch a Minecraft 1.21+ instance once in Modrinth App so it downloads Java 21," >&2
  echo "  install Java 21 on your PATH, or pass --java /absolute/path/to/java." >&2
  return 1
}

shlex_quote() {
  local s="$1"
  if [ -z "$s" ]; then
    printf "''"
    return 0
  fi
  # Safe unquoted POSIX shlex token
  case "$s" in
    *[!A-Za-z0-9_./:@%+=,-]*)
      # Prefer double quotes when free of double-quote specials (", \, $, `)
      case "$s" in
        *[\"\`\$\\]*)
          printf "'%s'" "$(printf '%s' "$s" | sed "s/'/'\\\\''/g")"
          ;;
        *)
          printf '"%s"' "$s"
          ;;
      esac
      ;;
    *)
      printf '%s' "$s"
      ;;
  esac
}

JAVA_BIN="$(find_java)"
echo "[setup-client] using Java: ${JAVA_BIN}"

ensure_verified_jar "$BOOTSTRAP_JAR" "$BOOTSTRAP_URL" "$BOOTSTRAP_SHA256"
ensure_verified_jar "$INSTALLER_JAR" "$INSTALLER_URL" "$INSTALLER_SHA256"

if [ "$SKIP_SYNC" -eq 0 ]; then
  echo "[setup-client] running initial client mod sync in ${INSTANCE_DIR}..."
  (
    cd "$INSTANCE_DIR" &&
      "$JAVA_BIN" -jar "$BOOTSTRAP_JAR" -g --bootstrap-no-update -s client "$PACK_URL"
  ) || exit "$?"
  echo "[setup-client] initial sync complete."
else
  echo "[setup-client] skipping initial sync (--skip-sync)."
fi

QUOTED_JAVA="$(shlex_quote "$JAVA_BIN")"
QUOTED_URL="$(shlex_quote "$PACK_URL")"

echo ""
echo "=== Pre-launch hook commands ==="
echo ""
echo "Modrinth App (Instance Settings -> Launch Hooks -> Pre-launch):"
echo "${QUOTED_JAVA} -jar ${BOOTSTRAP_JAR} -g --bootstrap-no-update -s client ${QUOTED_URL}"
echo ""
echo "Prism Launcher (Edit Instance -> Settings -> Custom Commands -> Pre-launch command):"
echo "\"\$INST_JAVA\" -jar ${BOOTSTRAP_JAR} -g --bootstrap-no-update -s client ${QUOTED_URL}"
