# Shared helpers for the bin/ scripts. Source this; don't execute it.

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
