#!/usr/bin/env bash
# Pull the latest changes for every git project in this folder,
# then start the dev servers for the projects that have one.
#
# Usage (from Git Bash):   ./pc-update-and-run.sh
#   --no-serve   only pull, don't start any servers
#
# Servers run in the background; their output goes to .logs/<project>.log.
# Press Ctrl+C to stop all of them.

ROOT="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$ROOT/.logs"
SERVE=1
[ "$1" = "--no-serve" ] && SERVE=0

# Prefer the real Python over the Windows Store stub.
PYTHON="$(command -v python || command -v python3 || command -v py)"

PIDS=()
URLS=()
ALREADY=()

cleanup() {
  if [ ${#PIDS[@]} -gt 0 ]; then
    echo
    echo "Stopping servers..."
    for pid in "${PIDS[@]}"; do
      # taskkill takes down the whole process tree on Windows (node, python, ...)
      taskkill //PID "$pid" //T //F >/dev/null 2>&1 || kill "$pid" 2>/dev/null
    done
  fi
  exit 0
}
trap cleanup INT TERM

# ---------- 1. Pull ----------
echo "=== Pulling latest changes ==="
# Repos are either a project folder itself or one level down (e.g. Dicez/DiceGameProject).
# $ROOT itself is the projectz repo (the pc- and laptop- setup files).
for dir in "$ROOT"/ "$ROOT"/*/ "$ROOT"/*/*/; do
  dir="${dir%/}"
  [ -d "$dir/.git" ] || continue
  case "$dir" in "$ROOT/backup"|"$ROOT/backup/"*) continue ;; esac
  # skip a nested repo whose parent folder is already a repo
  [ "$(dirname "$dir")" != "$ROOT" ] && [ -d "$(dirname "$dir")/.git" ] && continue
  name="${dir#$ROOT/}"
  [ "$dir" = "$ROOT" ] && name="projectz"

  printf '\n-- %s (%s)\n' "$name" "$(git -C "$dir" rev-parse --abbrev-ref HEAD)"

  if ! git -C "$dir" rev-parse --abbrev-ref '@{u}' >/dev/null 2>&1; then
    echo "   no upstream branch, skipping"
    continue
  fi
  if [ -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]; then
    echo "   ! uncommitted changes - pulling with --autostash"
    git -C "$dir" pull --rebase --autostash || echo "   ! pull failed, resolve it manually"
  else
    git -C "$dir" pull --ff-only || echo "   ! pull failed (branch has diverged?), resolve it manually"
  fi
done

[ "$SERVE" = 1 ] || { echo; echo "Done (servers not started)."; exit 0; }

# ---------- 2. Start servers ----------
echo
echo "=== Starting servers ==="
mkdir -p "$LOG_DIR"

port_in_use() {  # port -> true if something is listening on localhost
  (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null
}

start_server() {  # name dir url command...
  local name="$1" dir="$2" url="$3"; shift 3
  local port="${url##*:}"
  if [[ "$port" =~ ^[0-9]+$ ]] && port_in_use "$port"; then
    echo "-- $name: port $port is already in use - skipping (already running?)"
    ALREADY+=("$name  ->  $url   (was already running, not restarted)")
    return
  fi
  echo "-- $name: $*"
  (cd "$dir" && exec "$@") >"$LOG_DIR/$name.log" 2>&1 &
  PIDS+=($!)
  URLS+=("$name  ->  $url   (log: .logs/$name.log)")
}

for dir in "$ROOT"/*/; do
  dir="${dir%/}"
  name="$(basename "$dir")"

  # Sarivalto-style: the project ships its own Python server.
  if [ -f "$dir/tools/serve.py" ] && [ -n "$PYTHON" ]; then
    start_server "$name" "$dir" "http://localhost:8765" "$PYTHON" tools/serve.py
    continue
  fi

  # Planner-style: a server.py at the project root.
  if [ -f "$dir/server.py" ] && [ -n "$PYTHON" ]; then
    port="$(grep -oE 'else [0-9]+' "$dir/server.py" | grep -oE '[0-9]+' | head -1)"
    start_server "$name" "$dir" "http://localhost:${port:-?}" "$PYTHON" server.py
    continue
  fi

  # Static sites served with "python -m http.server <port>" (per .claude/launch.json).
  if [ -f "$dir/.claude/launch.json" ] && [ -n "$PYTHON" ] \
     && grep -q 'http.server' "$dir/.claude/launch.json"; then
    port="$(grep -oE '"port": *[0-9]+' "$dir/.claude/launch.json" | grep -oE '[0-9]+' | head -1)"
    if [ -n "$port" ]; then
      # use the exact arguments from launch.json (e.g. --directory site)
      mapfile -t args < <(node -e "const c=require(process.argv[1]).configurations[0];(c.runtimeArgs||[]).forEach(a=>console.log(a))" "$dir/.claude/launch.json" | tr -d '\r')
      start_server "$name" "$dir" "http://localhost:$port" "$PYTHON" "${args[@]}"
      continue
    fi
  fi

  # Node projects with a "start" script (Electron desktop apps are skipped -
  # they're apps, not servers).
  if [ -f "$dir/package.json" ]; then
    start_cmd="$(node -e "try{const s=require(process.argv[1]).scripts||{};console.log(s.start||'')}catch(e){}" "$dir/package.json")"
    if [ -n "$start_cmd" ] && ! echo "$start_cmd" | grep -q electron; then
      # Install dependencies if the project has any and they're missing.
      if node -e "const p=require(process.argv[1]);process.exit(Object.keys({...p.dependencies,...p.devDependencies}).length?0:1)" "$dir/package.json" \
         && [ ! -d "$dir/node_modules" ]; then
        echo "-- $name: installing dependencies"
        (cd "$dir" && npm install --silent)
      fi
      port="$(grep -oE 'PORT\)? *\|\| *[0-9]+' "$dir/server.js" 2>/dev/null | grep -oE '[0-9]+$' | head -1)"
      start_server "$name" "$dir" "http://localhost:${port:-?}" npm start
    fi
  fi
done

if [ ${#PIDS[@]} -eq 0 ]; then
  echo
  for u in "${ALREADY[@]}"; do echo "  $u"; done
  echo "No new servers to start."
  exit 0
fi

sleep 2
echo
echo "=== Running ==="
for u in "${URLS[@]}"; do echo "  $u"; done
for u in "${ALREADY[@]}"; do echo "  $u"; done
echo
echo "Press Ctrl+C to stop all servers."
wait
