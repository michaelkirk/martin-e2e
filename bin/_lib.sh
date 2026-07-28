# Shared helpers for the bin/ scripts. Source this; don't execute it.
#
# The scripts follow one shape, per component (martin, www, ios):
#   build-<foo>   build it
#   start-<foo>   start it (assumes build-<foo> has run)
#   run-<foo>     build-<foo> + start-<foo>
#   test-<foo>    test it (assumes build-<foo> has run, and its servers started)
#   ci-<foo>      build-<foo> + start what it needs + test-<foo>
# Nothing rebuilds "if needed": each script does its one job, every time.

# Load port defaults from the repo-root .env (see that file for the full list of
# consumers) WITHOUT clobbering variables already present in the environment, so
# command-line overrides like `WWW_PORT=9000 bin/test-www` keep working.
load_env() {
  local root="$1" line key val
  [[ -f "$root/.env" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"                  # strip comments
    [[ "$line" == *=* ]] || continue
    key="${line%%=*}"; key="${key//[[:space:]]/}"
    val="${line#*=}";  val="${val//[[:space:]]/}"
    [[ -n "$key" ]] || continue
    [[ -n "${!key:-}" ]] && continue    # already set in the environment: keep it
    export "$key=$val"
  done < "$root/.env"
}

# Open the Simulator app (booting Xcode's default device) and wait until a
# simulator is fully booted. macOS only.
boot_default_sim() {
  open -a Simulator
  until xcrun simctl list devices booted | grep -q Booted; do sleep 1; done
}

# require_submodules <root> <path>...
# Check out the submodules if any of the given paths is missing or empty.
require_submodules() {
  local root="$1" path; shift
  for path in "$@"; do
    if [[ -z "$(ls -A "$root/$path" 2>/dev/null)" ]]; then
      echo "Submodule $path is not checked out; initializing…" >&2
      git -C "$root" submodule update --init --recursive
      return
    fi
  done
}

# require_built <path> <what> <build-command>
# Exit with a pointer at the build script when a build product is missing —
# start-*/test-* build nothing themselves.
require_built() {
  [[ -e "$1" ]] && return 0
  echo "error: $2 is not built ($1 missing)" >&2
  echo "       run: $3" >&2
  exit 1
}

# Exit unless this is macOS with xcodegen installed (every ios script needs both).
require_xcode_tools() {
  if [[ "$(uname)" != "Darwin" ]]; then
    echo "error: the ios scripts need macOS + Xcode (the iOS Simulator); this host is $(uname)." >&2
    exit 1
  fi
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "error: xcodegen not found — install it with: brew install xcodegen" >&2
    exit 1
  fi
}

# start_server <command>...
# Start a server in the background and stop it when this script exits (however
# it exits). Used by the ci-* scripts, which start what test-* expects to find
# already running.
SERVER_PIDS=()
stop_servers() {
  local pid
  for pid in "${SERVER_PIDS[@]:-}"; do
    [[ -n "$pid" ]] || continue
    kill "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null   # don't return before they're actually gone
  done
  SERVER_PIDS=()
}
start_server() {
  "$@" &
  SERVER_PIDS+=("$!")
  trap stop_servers EXIT INT TERM
}

# wait_for_url <url> [seconds]
wait_for_url() {
  local url="$1" seconds="${2:-120}" _
  echo "==> Waiting for $url" >&2
  for _ in $(seq 1 "$seconds"); do
    if curl -fsS "$url" >/dev/null 2>&1; then
      echo "    up" >&2
      return 0
    fi
    sleep 1
  done
  echo "error: timed out waiting for $url" >&2
  return 1
}
