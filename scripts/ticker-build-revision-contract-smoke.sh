#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 273-ticker-build-revision: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/273-ticker-build-revision.md

export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller"
export PHAT_CONTROLLER_HOME="$AUTOMETTA_HOME" XDG_CONFIG_HOME="$HOME/.config"
export AUTOMETTA_CLAUDE_PROJECTS="$HOME/claude" AUTOMETTA_CODEX_SESSIONS="$HOME/codex"
export AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0 PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_TICKER_COLUMNS=120 AUTOMETTA_TICKER_ROWS=32 PHAT_CONTROLLER_FLEET_ONCE=true
mkdir -p "$HOME" "$scratch/bin" "$scratch/repo" "$AUTOMETTA_HOME/dashboard" "$AUTOMETTA_HOME/subscribers"
printf '{"repos":[],"fleet_totals":{}}\n' > "$AUTOMETTA_HOME/dashboard/data.json"
cat > "$scratch/bin/autometta" <<'STUB'
#!/usr/bin/env bash
[[ "$#" == 1 && "$1" == --version ]] || exit 2
printf 'autometta %s\n' "$FIXTURE_VERSION"
STUB
chmod +x "$scratch/bin/autometta"
export PATH="$scratch/bin:$PATH"

head_id="$(git -C "$root" rev-parse HEAD)"
other_id="$(git -C "$root" rev-parse HEAD^)"
[[ "$head_id" =~ ^[0-9a-f]{40,64}$ && "$other_id" =~ ^[0-9a-f]{40,64}$ ]] ||
  fail 'fixture needs two Git object IDs'
head7="${head_id:0:7}"
other7="${other_id:0:7}"
[[ "$head7" != "$other7" ]] || fail 'fixture revisions share a seven-character prefix'

check_frame() {
  local surface="$1" scenario="$2" version label frame
  local -a command
  case "$surface" in
    agent) command=(agent-ticker.sh "$scratch/repo" --once); label="agent ticker" ;;
    status) command=(status-ticker.sh --once --repo "$scratch/repo"); label="status ticker" ;;
    fleet) command=(attach.sh --fleet-ticker); label=fleet ;;
    *) fail "unknown surface $surface" ;;
  esac
  case "$scenario" in
    match) version="${head_id:0:8}" ;;
    mismatch) version="${other_id:0:8}" ;;
    unknown) version=unknown ;;
    *) fail "unknown scenario $scenario" ;;
  esac
  frame="$(FIXTURE_VERSION="$version" bash "$root/scripts/${command[0]}" "${command[@]:1}")" ||
    fail "$surface/$scenario did not render"
  if [[ "$scenario" == mismatch ]]; then
    [[ "$frame" == *"BUILD DRIFT: installed $other7, checkout $head7 ("* ]] ||
      fail "$surface/$scenario: expected drift with two seven-character revisions"
  else
    [[ "$frame" != *"BUILD DRIFT"* ]] || fail "$surface/$scenario: unexpected build drift"
  fi
  [[ "$frame" == *"autometta $head7 $label"* ]] ||
    fail "$surface/$scenario: expected header with checkout $head7"
}

export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.abbrev GIT_CONFIG_VALUE_0="${3:-8}"
git_abbrev="$(git -C "$root" rev-parse --short HEAD)"
[[ "$git_abbrev" == "${head_id:0:$GIT_CONFIG_VALUE_0}" ]] ||
  fail "fixture expected Git to abbreviate HEAD to $GIT_CONFIG_VALUE_0 characters"

surfaces=(agent status fleet)
scenarios=(match mismatch unknown)
[[ $# -lt 1 ]] || surfaces=("$1")
[[ $# -lt 2 ]] || scenarios=("$2")
for surface in "${surfaces[@]}"; do
  for scenario in "${scenarios[@]}"; do
    check_frame "$surface" "$scenario"
  done
done

# AUTOMETTA-CONTRACT-END
printf 'PASS: 273-ticker-build-revision\n'
