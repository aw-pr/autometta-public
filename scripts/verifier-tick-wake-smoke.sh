#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'touch "$tmp/finish"; rm -rf "$tmp"' EXIT
fail() { echo "FAIL verifier-tick-wake: $*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/197-wake-for-verifier-handoffs.md
export AUTOMETTA_HOME="$tmp/controller" AUTOMETTA_ROOT="$root" HOME="$tmp/home"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
repo="$tmp/repo"
stage=01-handoff
queue="$AUTOMETTA_HOME/tick-requests"
mkdir -p "$AUTOMETTA_HOME/subscribers" "$HOME" "$repo/state/envelopes" "$repo/state/verifiers" "$repo/stage-cards"
mkdir -m 0700 "$queue"
printf 'enabled: true\nrepo_path: "%s"\n' "$repo" > "$AUTOMETTA_HOME/subscribers/repo.yaml"
git init -qb dev "$repo"
card="$repo/stage-cards/$stage.md"
printf '# Handoff fixture\n' > "$card"
git -C "$repo" add stage-cards
git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm card
work="$tmp/repo-run-$stage"
git -C "$repo" worktree add -qb "autometta/$stage" "$work" dev
printf '{"stage_id":"%s","status":"pass","notes":"fixture"}\n' "$stage" > "$repo/state/envelopes/$stage.json"
printf '{"current_stage":null,"stages":[{"id":"%s","status":"stalled","verifier_attempts":0}]}' "$stage" > "$repo/state/state.yaml"
ctl() { "$root/bin/autometta" phat-controller "$@"; }
if ctl resume-to-verifier "$repo" 02-missing; then fail 'accepted missing stage'; fi
[[ ! -e "$queue/pending" ]] || fail 'refused resume requested a scan'
ctl resume-to-verifier "$repo" "$stage"
[[ -d "$queue/pending" ]] || fail 'successful resume failed to request a tick'
rmdir "$queue/pending"
# Register a real process, publish the verdict while it lives, then let it exit.
bash -c 'for ((i=0;i<200;i++)); do [[ -f "$1/finish" ]] && exit 0; sleep 0.1; done' fixture "$tmp" &
writer=$!
PID="$writer" yq -i '.stages[0].verifier_pid = (strenv(PID) | tonumber) | .stages[0].verifier_artefact = "state/verifiers/01-handoff.json"' "$repo/state/state.yaml"
"$root/scripts/register-agent.sh" "$repo" "$writer" verifier claude Fixture "$card" "$tmp/verifier.log" 60 "$work" >/dev/null
printf '{"stage_id":"%s","overall":"PASS"}\n' "$stage" > "$repo/state/verifiers/$stage.json"
sleep 0.2
kill -0 "$writer" || fail 'fixture verifier exited early'
[[ ! -e "$queue/pending" ]] || fail 'live verifier woke the scheduler on report write'
touch "$tmp/finish"
wait "$writer"
for ((i=0;i<100;i++)); do [[ -d "$queue/pending" ]] && break; sleep 0.1; done
[[ -d "$queue/pending" ]] || fail 'verifier exit failed to request a tick'
[[ "$(yq -r '.stages[0].status' "$repo/state/state.yaml")" == in_progress ]] || fail 'event handler made a landing decision'
# AUTOMETTA-CONTRACT-END
echo 'PASS verifier handoff wake-ups'
