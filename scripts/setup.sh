#!/usr/bin/env sh
# Checks prerequisites, installs dependencies, and runs Washing Advice.
# Does NOT install system software silently; prints instructions when missing.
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

while [ "$#" -gt 0 ]; do
  case "$1" in
    demo|full|install|check)
      MODE="$1"
      shift
      ;;
    --device)
      DEVICE="${2:-}"
      shift 2
      ;;
    --port)
      PORT="${2:-}"
      shift 2
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./scripts/setup.sh [demo|full|install|check] [--device DEVICE] [--port PORT]

Modes:
  demo     (default) Install app deps and launch the seeded, in-memory demo.
  full     Install server + app deps, start FastAPI locally, and launch the app.
  install  Check prerequisites and install dependencies without launching.
  check    Only check prerequisites and print detected versions.
EOF
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\nRun with --help for usage.\n' "$1" >&2
      exit 2
      ;;
  esac
done

section() {
  printf '\n==> %s\n' "$1"
}

missing=""

section "Checking prerequisites (mode: $MODE)"

if command -v flutter >/dev/null 2>&1; then
  printf '  [OK] flutter (%s)\n' "$(command -v flutter)"
  printf '       %s\n' "$(flutter --version 2>&1 | head -n 1)"
else
  printf '  [MISSING] flutter -- Required to install packages and run the app/demo.\n'
  printf '            Install: https://docs.flutter.dev/get-started/install\n'
  missing="$missing flutter"
fi

if command -v dart >/dev/null 2>&1; then
  printf '  [OK] dart (%s)\n' "$(command -v dart)"
  printf '       %s\n' "$(dart --version 2>&1 | head -n 1)"
else
  printf '  [MISSING] dart -- Usually bundled with Flutter; needed for wardrobe_core.\n'
  printf '            Install: https://dart.dev/get-dart\n'
  missing="$missing dart"
fi

if command -v uv >/dev/null 2>&1; then
  printf '  [OK] uv (%s)\n' "$(command -v uv)"
  printf '       %s\n' "$(uv --version 2>&1 | head -n 1)"
elif [ "$MODE" = "full" ]; then
  printf '  [MISSING] uv -- Required in full mode to run the FastAPI backend.\n'
  printf '            Install: https://docs.astral.sh/uv/getting-started/installation/\n'
  missing="$missing uv"
else
  printf '  [OPTIONAL] uv not found (only needed for "full" mode or server/ tests).\n'
fi

if [ -n "$missing" ]; then
  printf '\nMissing required tool(s):%s. Install them and re-run this script.\n' "$missing" >&2
  exit 1
fi

if [ "$MODE" = "check" ]; then
  printf '\nAll required prerequisites are available.\n'
  exit 0
fi

section "Installing Flutter app dependencies"
(cd "$APP_DIR" && flutter pub get)

if [ "$MODE" = "full" ] || { [ "$MODE" = "install" ] && command -v uv >/dev/null 2>&1; }; then
  section "Installing FastAPI server dependencies"
  (cd "$SERVER_DIR" && uv sync --group dev)
fi

if [ "$MODE" = "install" ]; then
  printf '\nDependencies installed.\n'
  printf '  Run demo:         ./scripts/setup.sh demo\n'
  printf '  Run server + app: ./scripts/setup.sh full\n'
  exit 0
fi

if [ "$MODE" = "demo" ]; then
  section "Starting Washing Advice demo on '$DEVICE' (no backend needed)"
  cd "$APP_DIR"
  exec flutter run -t lib/main_demo.dart -d "$DEVICE"
fi

# Mode: full
SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
    section "Stopping local FastAPI server (PID $SERVER_PID)"
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

section "Starting FastAPI server on http://127.0.0.1:$PORT"
(cd "$SERVER_DIR" && exec uv run uvicorn app.main:app --host 127.0.0.1 --port "$PORT") &
SERVER_PID=$!

i=0
ready=0
while [ "$i" -lt 30 ]; do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    printf 'Server exited early.\n' >&2
    exit 1
  fi
  if command -v curl >/dev/null 2>&1; then
    if curl -fsS "http://127.0.0.1:$PORT/v1/health" >/dev/null 2>&1; then
      printf '  [OK] Server healthy at http://127.0.0.1:%s/v1/health\n' "$PORT"
      ready=1
      break
    fi
  fi
  i=$((i + 1))
  sleep 0.5
done

if [ "$ready" -eq 0 ]; then
  printf '  [WARN] Could not verify /v1/health within 15 s; continuing anyway.\n'
fi

section "Starting Washing Advice app on '$DEVICE'"
printf '  Tip: the server uses the deterministic fake provider by default.\n'
printf '  Copy server/.env.example to server/.env to enable Gemini or Tavily.\n'
(cd "$APP_DIR" && flutter run -d "$DEVICE")
