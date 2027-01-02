#!/usr/bin/env sh
# Checks prerequisites, installs dependencies, and runs Washing Advice.
#
# Installs nothing on the system: when a tool is missing it says where to get it
# and stops. Packages go where Flutter and uv normally keep them. It never
# creates or changes a .env file.
#
# Usage:
#   ./scripts/setup.sh [demo|full|install|check] [--device DEVICE] [--port PORT]
set -eu

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)"
APP_DIR="$REPO_ROOT/app"
SERVER_DIR="$REPO_ROOT/server"

MODE="demo"
DEVICE="chrome"
PORT="8000"

usage() {
  cat <<'USAGE'
Usage: ./scripts/setup.sh [demo|full|install|check] [--device DEVICE] [--port PORT]

Modes:
  demo     (default) Install app packages and open the demo. No server needed.
  full     Install server and app packages, start the server, open the app.
  install  Install packages without starting anything.
  check    Only look for the tools and print their versions.

DEVICE is where Flutter runs the app: chrome (default), or any id printed by
"flutter devices".
USAGE
}

need_value() {
  if [ "$#" -lt 2 ] || [ -z "$2" ]; then
    printf '%s needs a value.\n' "$1" >&2
    exit 2
  fi
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    demo|full|install|check) MODE="$1"; shift ;;
    --device) need_value "$@"; DEVICE="$2"; shift 2 ;;
    --port) need_value "$@"; PORT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *)
      printf 'Unknown argument: %s\nRun with --help for usage.\n' "$1" >&2
      exit 2
      ;;
  esac
done

case "$PORT" in
  *[!0-9]*) printf 'Not a port number: %s\n' "$PORT" >&2; exit 2 ;;
esac

section() {
  printf '\n==> %s\n' "$1"
}

missing=""

section "Checking prerequisites (mode: $MODE)"

if command -v flutter >/dev/null 2>&1; then
  # Read whole and then cut, so Flutter is never stopped halfway through by a
  # pipe that closed early.
  flutter_version="$(flutter --version 2>/dev/null)" || {
    printf '  [BROKEN] "flutter --version" failed. Run it by hand to see why.\n' >&2
    exit 1
  }
  flutter_version="$(printf '%s\n' "$flutter_version" | grep '^Flutter ' | head -n 1)"
  printf '  [OK] flutter (%s)\n' "$(command -v flutter)"
  printf '       %s\n' "$flutter_version"
  # Flutter's own build steps break on a space in its path, with an error that
  # does not mention the space.
  case "$(command -v flutter)" in
    *' '*) printf '  [WARN] Flutter is in a folder with a space in its name; builds can fail there.\n' ;;
  esac
  # CI's pin is the one version known to work, so it is read and not repeated.
  wanted="$(sed -n 's/^ *flutter-version: *\([0-9.]*\).*/\1/p' "$REPO_ROOT/.github/workflows/ci.yml" | head -n 1)"
  case "$flutter_version" in
    "Flutter $wanted "*) ;;
    *) printf '  [WARN] This project is tested with Flutter %s. If packages fail to resolve, use that version.\n' "$wanted" ;;
  esac
else
  printf '  [MISSING] flutter -- needed to run the app and the demo (it includes Dart).\n'
  printf '            Get it: https://docs.flutter.dev/get-started/install\n'
  missing="$missing flutter"
fi

if command -v uv >/dev/null 2>&1; then
  printf '  [OK] uv (%s)\n' "$(command -v uv)"
  printf '       %s\n' "$(uv --version)"
elif [ "$MODE" = "full" ]; then
  printf '  [MISSING] uv -- needed to run the server. It fetches the right Python itself.\n'
  printf '            Get it: https://docs.astral.sh/uv/getting-started/installation/\n'
  missing="$missing uv"
else
  printf '  [OPTIONAL] uv not found. Only the server needs it (full mode).\n'
fi

# Needed to tell whether the server has started.
if [ "$MODE" = "full" ] && ! command -v curl >/dev/null 2>&1; then
  printf '  [MISSING] curl -- used to check that the server has started.\n'
  missing="$missing curl"
fi

if [ -n "$missing" ]; then
  printf '\nMissing:%s. Install and run this again.\n' "$missing" >&2
  exit 1
fi

if [ "$MODE" = "check" ]; then
  printf '\nEverything this mode needs is here.\n'
  exit 0
fi

section "Installing app packages"
(cd "$APP_DIR" && flutter pub get)

if [ "$MODE" = "full" ] || { [ "$MODE" = "install" ] && command -v uv >/dev/null 2>&1; }; then
  section "Installing server packages"
  (cd "$SERVER_DIR" && uv sync --group dev --frozen)
fi

if [ "$MODE" = "install" ]; then
  printf '\nPackages installed.\n'
  printf '  Open the demo:   ./scripts/setup.sh\n'
  printf '  Server and app:  ./scripts/setup.sh full\n'
  exit 0
fi

if [ "$MODE" = "demo" ]; then
  section "Opening the demo on '$DEVICE' (no server needed; the first build takes a minute or two)"
  cd "$APP_DIR"
  exec flutter run -t lib/main_demo.dart -d "$DEVICE"
fi

# Mode: full.
HEALTH_URL="http://127.0.0.1:$PORT/v1/health"

# Asked first, because whatever already holds the port would answer the health
# check below and look like the server this script started. curl's exit code 7
# is "nothing is listening"; anything else means something is.
port_answer=0
curl -s -o /dev/null --max-time 3 "$HEALTH_URL" || port_answer=$?
if [ "$port_answer" -ne 7 ]; then
  printf 'Port %s is already in use. Close what is using it, or pass --port with another number.\n' "$PORT" >&2
  exit 1
fi

SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
    section "Stopping the server"
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

section "Starting the server on http://127.0.0.1:$PORT"
(cd "$SERVER_DIR" && exec uv run --frozen uvicorn app.main:app --host 127.0.0.1 --port "$PORT") &
SERVER_PID=$!

tries=0
until curl -fsS --max-time 2 "$HEALTH_URL" >/dev/null 2>&1; do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    printf 'The server stopped before it was ready. Its message is above.\n' >&2
    exit 1
  fi
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ]; then
    printf 'The server did not answer %s within a minute.\n' "$HEALTH_URL" >&2
    exit 1
  fi
  sleep 1
done
printf '  [OK] The server answers at %s\n' "$HEALTH_URL"

section "Opening the app on '$DEVICE'"
printf '  Scans return made-up answers until a key is set: see server/.env.example.\n'
if [ "$PORT" != "8000" ]; then
  printf '  The app looks for port 8000. Change its server address to http://localhost:%s in Settings.\n' "$PORT"
fi
(cd "$APP_DIR" && flutter run -d "$DEVICE")
