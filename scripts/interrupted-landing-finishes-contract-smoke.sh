#!/usr/bin/env bash
# A tick that dies while it lands a verified stage: the next fire finishes the
# landing. A run tree somebody else changed still stalls.
set -euo pipefail
IFS=$'\n\t'
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"; scratch="$(cd "$scratch" && pwd -P)"
name=setup
mkdir "$scratch/pids"
cleanup() {
  local p
  while IFS= read -r p; do kill "$p" 2>/dev/null || true; done < <(cat "$scratch/pids/"* 2>/dev/null)
  rm -rf "$scratch"
}
trap cleanup EXIT
fail() { printf 'FAIL: 498-interrupted-landing-finishes: %s: %s\n' "$name" "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/498-interrupted-landing-finishes.md
export AUTOMETTA_ROOT="$root" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export HOME="$scratch/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0 PYTHONDONTWRITEBYTECODE=1
export real_git real_mv FIXTURE_PIDS
real_git="$(command -v git)" real_mv="$(command -v mv)"
unset DIE_WHEN AUTOMETTA_PIPELINE_PAIR_ON
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$AUTOMETTA_ESCALATIONS" "$scratch/bin"
printf '%s\n' '#!/bin/sh' 'printf "HOLD\toffline fixture\n"' >"$scratch/bin/git-push-check"

# A fire runs in a process group of its own. After each git or mv command the
# shim looks at the repository. Once the landing has reached the point that
# DIE_WHEN names, it kills the whole group, as a stopped host would.
cat >"$scratch/bin/landing-point" <<'SH'
#!/usr/bin/env bash
g() { "$real_git" -C "$REPO" "$@" 2>/dev/null; }
run="$(g rev-parse -q --verify "refs/heads/autometta/$STAGE")" || exit 1
if [[ "$run" != "$RUN_BEFORE" && ! -e "$SEEN/commit" ]]; then printf '%s\n' "$run" >"$SEEN/commit"; fi
on_dev() { g merge-base --is-ancestor "$1" refs/heads/dev; }
case "$DIE_WHEN" in
  verdict) grep -Eq '"event": ?"verdict"' "$REPO/state/uat/$STAGE/attempts.jsonl" 2>/dev/null ;;
  facts) [[ "$run" == "$RUN_BEFORE" ]] && ! cmp -s "$WORK/memory/facts.jsonl" "$SEEN/ledger" ;;
  committed) [[ "$run" != "$RUN_BEFORE" ]] && ! on_dev "$run" ;;
  rebased) [[ "$(g rev-parse dev)" != "$DISPATCHED" ]] && g merge-base --is-ancestor dev "$run" && ! on_dev "$run" ;;
  landed) [[ "$run" != "$RUN_BEFORE" ]] && on_dev "$run" ;;
  recorded) yq -o=json . "$REPO/state/state.yaml" 2>/dev/null | jq -e --arg id "$STAGE" '
      .stages[] | select(.id == $id) | .status == "in_progress" and .integration.state == "merged"' >/dev/null 2>&1 ;;
  *) exit 1 ;;
esac
SH
cat >"$scratch/bin/git" <<'SH'
#!/usr/bin/env bash
if [[ "${DIE_WHEN:-}" == rebasing ]]; then
  args=()
  for arg in "$@"; do
    args+=("$arg")
    if [[ "$arg" == rebase && ! -e "$SEEN/died" ]]; then args+=(--exec false); : >"$SEEN/died"; fi
  done
  if [[ -e "$SEEN/died" ]]; then
    "$real_git" -C "$REPO" rev-parse "refs/heads/autometta/$STAGE" >"$SEEN/commit"
    "$real_git" "${args[@]}"
    kill -KILL 0
  fi
fi
"$real_git" "$@"
rc=$?
if [[ -n "${DIE_WHEN:-}" && "$DIE_WHEN" != rebasing && ! -e "$SEEN/died" ]] && landing-point; then
  : >"$SEEN/died"; kill -KILL 0
fi
exit "$rc"
SH
cat >"$scratch/bin/mv" <<'SH'
#!/usr/bin/env bash
"$real_mv" "$@"
rc=$?
if [[ "${DIE_WHEN:-}" == recorded && ! -e "$SEEN/died" ]] && landing-point; then
  : >"$SEEN/died"; kill -KILL 0
fi
exit "$rc"
SH
chmod +x "$scratch/bin/"*
export PATH="$scratch/bin:$PATH"

cat >"$scratch/fire.sh" <<'SH'
set -euo pipefail
IFS=$'\n\t'
source "$AUTOMETTA_ROOT/scripts/tick.sh"
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
budget_gate_dispatch() { return 0; }
budget_drain_active() { return 1; }
budget_ensure_window() { return 0; }
budget_pause_active() { return 1; }
budget_check_caps() { return 0; }
commit_state_branch() { return 0; }
ensure_yq_or_halt() { return 0; }
quota_write_repo_state() { return 0; }
network_preflight_ok() { return 0; }
agent() { # stage field
  sleep 7195 </dev/null >/dev/null 2>&1 &
  printf '%s\n' "$!" >>"$FIXTURE_PIDS"
  state_apply_json "$repo/state/state.yaml" "(.stages[] | select(.id == \$id)).$2 = \$pid" --arg id "$1" --argjson pid "$!"
}
spawn_worker_for_stage() {
  repo="$2"; local id; id="$(basename "$1" .md)"
  printf 'verified\n' >>"$3/work.txt"
  printf 'new\n' >"$3/added.txt"
  if [[ -n "${SELF_COMMIT:-}" ]]; then
    git -C "$3" add work.txt added.txt
    git -C "$3" -c user.name=W -c user.email=w@local commit -qm "$id: own commit"
  fi
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:["work.txt"],notes:"fixture"}' >"$2/state/envelopes/$id.json"
  agent "$id" worker_pid
}
spawn_verifier_for_stage() {
  repo="$2"; local id; id="$(basename "$1" .md)"
  agent "$id" verifier_pid
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)).verifier_artefact = ("state/verifiers/" + $id + ".json")' --arg id "$id"
}
_process_repo_locked "$1" ""
SH

rgit() { "$real_git" -C "$repo" "$@"; }
wgit() { "$real_git" -C "$work" "$@"; }
tip() { rgit rev-parse "$1"; }
stage_json() { yq -o=json . "$yaml" | jq -c --arg id "$stage" '.stages[] | select(.id == $id)'; }
st() { stage_json | jq -r "$1 // empty"; }
say() { tail -n 3 "$scratch/$name.log" | cut -c1-300 | tr '\n' '|'; }
fire() { # [point to die at]
  python3 -I -c 'import subprocess,sys; subprocess.run(sys.argv[1:], start_new_session=True, stdin=subprocess.DEVNULL)' \
    env DIE_WHEN="${1:-}" SEEN="$seen" REPO="$repo" WORK="$work" STAGE="$stage" DISPATCHED="$dispatched" RUN_BEFORE="$run_before" \
    bash "$scratch/fire.sh" "$repo" >>"$scratch/$name.log" 2>&1 || true
}
fire_until() { local i; for i in 1 2 3 4; do fire; [[ -z "$(st "$2")" ]] || return 0; done; fail "setup: $1: $(say)"; }
# A stopped agent leaves the list, so that cleanup never signals a reused pid.
stop() {
  local i left
  left="$(grep -vx -- "$1" "$FIXTURE_PIDS" || true)"
  kill "$1" 2>/dev/null || true
  for i in $(seq 1 300); do
    if ! kill -0 "$1" 2>/dev/null; then printf '%s\n' "$left" | sed '/^$/d' >"$FIXTURE_PIDS"; return 0; fi
    sleep 0.1
  done
  fail "setup: $1 still runs"
}
fact() { # object
  jq -nc --arg o "$1" '{subject:"10-earlier",predicate:"failed-criterion",object:$o,source:"state/verifiers/10-earlier.json",agent:"phat-controller <phat-controller@local>",recorded_at:"2026-12-01",stage_id:"10-earlier"}'
}

# One stage through real fires, up to a finished verifier with a PASS.
verified() {
  name="${1//_/-}" dispatched="" run_before=""; stage="11-$name" repo="$scratch/$name/repo" seen="$scratch/$name/seen"
  yaml="$repo/state/state.yaml" work="$scratch/$name/none" FIXTURE_PIDS="$scratch/pids/$name"; : >"$FIXTURE_PIDS"
  mkdir -p "$repo/stage-cards" "$repo/memory" "$seen"
  "$real_git" init -q -b dev "$repo"; rgit config user.name F; rgit config user.email f@local
  printf 'state/**\n' >"$repo/.gitignore"
  printf 'memory/facts.jsonl merge=union\n' >"$repo/.gitattributes"
  fact seeded >"$repo/memory/facts.jsonl"
  printf 'one\ntwo\n' | tee "$repo/work.txt" >"$repo/other.txt"
  printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** F <f@local>\n- **Worker:** GPT <gpt-6-2-sol@local>\n- **Verifier:** Claude <claude-opus-5-6@local>\n- **Dispatch:** serial\n\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n' "$stage" >"$repo/stage-cards/$stage.md"
  rgit add -A; rgit commit -qm seed
  mkdir -p "$repo/state/"{verifiers,envelopes,logs}
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":100}' >"$yaml"
  printf '%s\n' '{"version":1,"token_cap_total":100000000,"tokens_spent":0,"clock_tick_cap":1000,"clock_ticks_used":0,"idle_ticks_used":0,"consecutive_failure_cap":9,"consecutive_failures":0,"wall_clock_cap_seconds":100000,"wall_clock_elapsed_seconds":0,"halted":false}' >"$repo/state/budget.json"
  "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/$stage.md" >"$scratch/$name.log" 2>&1 || fail "setup: not queued: $(say)"
  dispatched="$(tip dev)"
  fire_until 'no worker' .worker_pid; stop "$(st .worker_pid)"
  fire_until 'no verifier' .verifier_pid
  work="$(rgit worktree list --porcelain | sed -n 's/^worktree //p' | grep -- "$stage")" || fail "setup: no run worktree"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$stage.json"
  stop "$(st .verifier_pid)"
  jq -cn --arg id "$stage" '{stage_id:$id,role:"worker",tier:"T1",total_tokens:1200,cost_usd_est:0.42}' >>"$repo/state/cost-log.jsonl"
  fact queued >"$repo/state/facts-pending.jsonl"
  "$root/scripts/facts-lint.sh" "$repo/state/facts-pending.jsonl" >/dev/null 2>&1 || fail "setup: the queued fact is not valid"
  run_before="$(tip "autometta/$stage")"
  cp "$work/memory/facts.jsonl" "$seen/ledger"
}
move() { printf 'moved\n' >>"$repo/$1"; rgit commit -qam "moved $1"; }
die_at() {
  fire "$1"
  [[ -e "$seen/died" ]] || fail "setup: the landing never reached '$1': $(say)"
  [[ "$(st .status)" == in_progress ]] || fail "setup: the dead fire left the stage $(st .status)"
}
times() { { rgit show dev:memory/facts.jsonl; cat "$repo/state/facts-pending.jsonl" 2>/dev/null || true; } | jq -rs "[.[] | select($1)] | length"; }

# The stage is finished, exactly once, and dev holds the verified work.
finished() { # <true|null rebased>
  local commit landed
  [[ "$(st .status)" == completed ]] || fail "the next fire left the stage $(st .status) ($(st .stall_marker)): $(say)"
  commit="${2:-$(cat "$seen/commit")}"
  landed="$(rgit log dev --format=%H --grep="^$stage: ")"
  [[ "$landed" =~ ^[0-9a-f]{40}$ ]] || fail "dev holds the stage's commit $(grep -c . <<<"$landed") times, not once"
  stage_json | jq -e --arg c "$commit" --arg l "$landed" --argjson r "$1" '
    .commit == $l and .stall_marker == null and .integration.state == "merged" and .integration.head == $c
    and .integration.rebased == $r and .integration.rebased_tip == (if $r then $l else null end)' >/dev/null ||
    fail "the record is $(stage_json | jq -c '{commit,stall_marker,integration}'), for commit $commit landed as $landed"
  [[ "$(rgit show dev:work.txt)" == $'one\ntwo\nverified' && "$(rgit show dev:added.txt)" == new ]] || fail "dev does not hold the verified work"
  [[ ! -d "$work" ]] && ! rgit rev-parse -q --verify "refs/heads/autometta/$stage" >/dev/null || fail "the run worktree or branch was left behind"
  [[ -z "$(rgit status --porcelain)" ]] || fail "the operator's checkout is dirty: $(rgit status --porcelain | head -n 2)"
  counted_once
}
counted_once() {
  local n
  [[ "$(jq -r .consecutive_failures "$repo/state/budget.json")" == 0 ]] || fail "a failure was counted"
  [[ -z "$(find "$AUTOMETTA_ESCALATIONS" -type f -name "*$stage*")" ]] || fail "an escalation was written"
  n="$(jq -s --arg id "$stage" '[.[] | select(.stage_id == $id and .role == "verifier")] | length' "$repo/state/cost-log.jsonl")"
  [[ "$n" == 1 ]] || fail "the verifier has $n cost rows, not 1"
  n="$(jq -s '[.[] | select(.event == "landed")] | length' "$repo/state/uat/$stage/attempts.jsonl")"
  [[ "$n" == 1 ]] || fail "the attempt ledger has $n landed events, not 1"
  n="$(jq -s '[.[] | select(.event == "verdict")] | length' "$repo/state/uat/$stage/attempts.jsonl")"
  [[ "$n" == 1 ]] || fail "the attempt ledger has $n verdicts, not 1"
  n="$(cat "$AUTOMETTA_HOME/lifecycle-events/"*.json | jq -s --arg id "$stage" '[.[] | select(.stage == $id and .kind == "stage_landed")] | length')"
  [[ "$n" == 1 ]] || fail "$n landing notices were published, not 1"
  n="$(times '.object == "queued"')"; [[ "$n" == 1 ]] || fail "the queued fact is recorded $n times, not once"
  # Both figures the attempt ledger gives for the stage, each once.
  local figures
  figures="$({ rgit show dev:memory/facts.jsonl; cat "$repo/state/facts-pending.jsonl" 2>/dev/null || true; } |
    jq -r --arg id "$stage" 'select(.predicate == "measured" and .stage_id == $id) | .object | split("=")[0]' | sort | tr '\n' ' ')"
  [[ "$figures" == "cost_usd_est total_tokens " ]] || fail "the measured facts are [$figures], not one token total and one cost"
  local by=1; [[ -z "${SELF_COMMIT:-}" ]] || by=0
  n="$(times ".predicate == \"verified-by\" and .stage_id == \"$stage\"")"; [[ "$n" == "$by" ]] || fail "the verified-by fact is recorded $n times, not $by"
}
# dev, the run branch, what the run worktree is on and everything in it. The
# fact ledger is left out, because the dead tick may have been writing it.
picture() {
  tip dev; tip "autometta/$stage"; wgit rev-parse HEAD
  wgit status --porcelain --untracked-files=all -- . ':(exclude)state' ':(exclude)memory/facts.jsonl'
  (cd "$work" && find . -path ./state -prune -o -path ./.git -prune -o -path ./memory -prune -o -type f -print | sort | while IFS= read -r f; do printf '%s ' "$f"; shasum <"$f"; done)
}
refused() { # what somebody else did
  local before; before="$(picture)"; fire
  [[ "$(st .status) $(st .stall_marker)" == "stalled verifier_changed_tree" ]] || fail "$1: the stage is $(st .status) ($(st .stall_marker)), not stalled"
  [[ -d "$work" ]] || fail "$1: the run worktree is gone"
  [[ "$(picture)" == "$before" ]] || fail "$1: the refusal changed dev, the run branch or the tree: $(diff <(printf '%s\n' "$before") <(picture) | grep '^[<>]' | head -n 3 | tr '\n' '|')"
}

again() { rm "$seen/died"; }
case_verdict() { verified verdict; die_at verdict; [[ "$(tip "autometta/$stage")" == "$run_before" ]] || fail "setup: it died after the commit"; fire; finished null "$(st .integration.head)"; }
case_uninterrupted() { verified uninterrupted; move other.txt; fire; finished true "$(st .integration.head)"; }
# The worker's files are staged and the landing facts written, but no commit
# exists. A tick that never puts the ledger in that state cannot die there.
case_facts() {
  verified facts; fire facts
  if [[ ! -e "$seen/died" ]]; then finished null "$(st .integration.head)"; return 0; fi
  move other.txt
  [[ "$(st .status)" == in_progress ]] || fail "setup: the dead fire left the stage $(st .status)"
  fact late >>"$repo/state/facts-pending.jsonl"
  fire; finished true "$(st .integration.head)"
  [[ "$(times '.object == "late"')" == 1 ]] || fail "a fact queued between the fires is recorded $(times '.object == "late"') times, not once"
}
case_committed() {
  verified committed; die_at committed
  fact late >>"$repo/state/facts-pending.jsonl"
  fire; finished null
  [[ "$(times '.object == "late"')" == 1 ]] || fail "a fact queued between the fires is recorded $(times '.object == "late"') times, not once"
}
case_committed_then_moved() { verified committed_then_moved; die_at committed; move other.txt; fire; finished true; }
case_rebasing() { verified rebasing; move other.txt; die_at rebasing; fire; finished true; }
case_rebasing_then_moved() { verified rebasing_then_moved; move other.txt; die_at rebasing; move other.txt; fire; finished true; }
# Three deaths in one landing.
case_repeatedly() {
  verified repeatedly; die_at committed; again; move other.txt; die_at rebased; again; move other.txt; die_at landed; fire; finished true
}
case_rebased() { verified rebased; move other.txt; die_at rebased; fire; finished true; }
# dev changes the same file again, which is still no overlap with the stage.
case_rebased_then_moved() { verified rebased_then_moved; move other.txt; die_at rebased; move other.txt; fire; finished true; }
case_landed() { verified landed; die_at landed; fire; finished null; }
case_landed_after_rebase() { verified landed_after_rebase; move other.txt; die_at landed; fire; finished true; }
case_landed_then_moved() {
  verified landed_then_moved; move other.txt; die_at landed; move other.txt; local dev; dev="$(tip dev)"
  fire; [[ "$(tip dev)" == "$dev" ]] || fail "dev moved although it already held the commit"
  finished true
}
case_landed_in_place_then_moved() {
  verified landed_in_place_then_moved; die_at landed; move other.txt; local dev; dev="$(tip dev)"
  fire; [[ "$(tip dev)" == "$dev" ]] || fail "dev moved although it already held the commit"
  finished null
}
case_recorded_then_moved() {
  verified recorded_then_moved; move other.txt; die_at recorded; move other.txt; local dev; dev="$(tip dev)"
  fire; [[ "$(tip dev)" == "$dev" ]] || fail "dev moved although it already held the commit"
  finished true
}
case_recorded() { verified recorded; move other.txt; die_at recorded; fire; finished true; }
case_self_committed() {
  export SELF_COMMIT=1; verified self_committed
  printf '%s\n' "$run_before" >"$seen/commit"
  move other.txt; die_at rebased; fire; finished true; unset SELF_COMMIT
}
case_overlap() {
  verified overlap; die_at committed; move work.txt; local dev; dev="$(tip dev)"; fire
  [[ "$(st .status) $(st .integration.state)" == "completed awaiting" ]] || fail "the stage is $(st .status) ($(st .stall_marker)), integration $(st .integration.state)"
  [[ "$(tip dev)" == "$dev" && "$(tip "autometta/$stage")" == "$(cat "$seen/commit")" && "$(st .integration.head)" == "$(cat "$seen/commit")" ]] || fail "dev or the run branch moved"
}
# A second stage was started beside this one and lands only behind it.
case_tail() {
  verified tail; local head="$stage" pid tail=12-tail
  sleep 7195 </dev/null >/dev/null 2>&1 & pid=$!; printf '%s\n' "$pid" >>"$FIXTURE_PIDS"
  yq -o=json . "$yaml" | jq --arg h "$head" --arg t "$tail" --arg b "$dispatched" --argjson pid "$pid" '
    .stages += [(.stages[0] | del(.verifier_pid, .verifier_artefact, .verifier_started_at, .verifier_completed_at, .verifier_completed_receipt)
      | .id = $t | .worker_pid = $pid | .started_at = (now | todate) | .lands_after = $h)]
    | .pipeline_pair = {head: $h, tail: $t, base_tip: $b, phase: "dispatched", rebase_required: false}' >"$seen/state.json"
  sed "s/$head/$tail/" "$repo/stage-cards/$head.md" >"$seen/card"; cp "$seen/card" "$repo/stage-cards/$tail.md"
  rgit add stage-cards; rgit commit -qm 'tail card'
  yq -P . "$seen/state.json" >"$yaml"
  die_at landed; fire; finished true
  yq -o=json . "$yaml" | jq -e --arg h "$head" --arg t "$tail" '
    .pipeline_pair.phase == "head-landed" and .pipeline_pair.rebase_required == true and .current_stage == $t
    and any(.stages[]; .id == $t and .status == "in_progress" and .lands_after == $h)' >/dev/null ||
    fail "the waiting tail was not told that its head landed: $(yq -o=json . "$yaml" | jq -c '{pipeline_pair,current_stage}')"
}
# The waiting stage has its own verdict by the time of the next fire. The
# interrupted one still lands first.
case_tail_ready() {
  verified tail_ready; local head="$stage" tail=12-tail headwork="$work" twork="${repo}-run-12-tail" n
  move other.txt; die_at rebased
  rgit worktree add -q -b "autometta/$tail" "$twork" "$dispatched"; ln -s "$repo/state" "$twork/state"
  printf 'tail\n' >"$twork/tail.txt"
  sed "s/$head/$tail/" "$repo/stage-cards/$head.md" >"$repo/stage-cards/$tail.md"
  rgit add stage-cards; rgit commit -qm 'tail card'
  jq -n --arg id "$tail" '{stage_id:$id,status:"pass",deliverables:["tail.txt"],notes:"fixture"}' >"$repo/state/envelopes/$tail.json"
  jq -n --arg id "$tail" '{stage_id:$id,overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$tail.json"
  yq -o=json . "$yaml" | jq --arg h "$head" --arg t "$tail" --arg b "$dispatched" '
    .stages += [(.stages[0] | del(.verifier_completed_at, .verifier_completed_receipt, .integration)
      | .id = $t | .worker_pid = null | .lands_after = $h | .verifier_artefact = "state/verifiers/" + $t + ".json")]
    | .pipeline_pair = {head: $h, tail: $t, base_tip: $b, phase: "dispatched", rebase_required: false}' >"$seen/state.json"
  yq -P . "$seen/state.json" >"$yaml"
  for n in 1 2 3; do fire; stage="$tail"; [[ "$(st .status)" == in_progress ]] || break; stage="$head"; done
  [[ "$(st .status) $(st .integration.state)" == "completed merged" ]] || fail "the waiting stage is $(st .status) ($(st .stall_marker)), integration $(st .integration.state): $(say)"
  [[ "$(rgit log dev --format=%s | sed -n '1,2p' | cut -d: -f1 | tr '\n' ' ')" == "$tail $head " ]] || fail "dev was built in the order $(rgit log dev --format=%s | tr '\n' '|')"
  stage="$head" work="$headwork"; finished true
}

case_changed() { verified changed; printf 'x\n' >>"$work/work.txt"; refused 'a file the verifier changed'; }
case_changed_commit() { verified changed_commit; wgit add work.txt added.txt; wgit commit -qm "$stage: fixture"; refused 'a commit the verifier made'; }
# Somebody edits one file and adds another after the tick died.
meddle() { printf 'x\n' >>"$work/work.txt"; printf 'x\n' >"$work/extra.txt"; }
case_changed_after_facts() { verified changed_after_facts; fire facts; [[ -e "$seen/died" ]] || return 0; meddle; refused 'a change before the commit'; }
case_changed_after_commit() { verified changed_after_commit; die_at committed; meddle; refused 'a change after the commit'; }
case_changed_while_rebasing() { verified changed_while_rebasing; move other.txt; die_at rebasing; meddle; refused 'a change during the rebase'; }
case_committed_while_rebasing() {
  verified committed_while_rebasing; move other.txt; die_at rebasing; meddle
  wgit add work.txt extra.txt; wgit commit -qm 'somebody else'; refused 'a commit made during the rebase'
}
case_changed_after_rebase() { verified changed_after_rebase; move other.txt; die_at rebased; meddle; refused 'a change after the rebase'; }
case_changed_after_landing() { verified changed_after_landing; move other.txt; die_at landed; meddle; refused 'a change after dev was moved'; }
case_changed_after_record() { verified changed_after_record; move other.txt; die_at recorded; meddle; refused 'a change after the integration was recorded'; }
amend() { printf 'x\n' >>"$work/work.txt"; wgit commit -q --amend --no-edit work.txt; }
case_amended_commit() { verified amended_commit; die_at committed; amend; refused 'an amended landing commit'; }
case_amended_rebase() { verified amended_rebase; move other.txt; die_at rebased; amend; refused 'an amended rebased commit'; }

finishes=(uninterrupted committed verdict committed-then-moved facts rebasing rebasing-then-moved rebased rebased-then-moved
  landed landed-after-rebase landed-then-moved landed-in-place-then-moved recorded recorded-then-moved repeatedly self-committed overlap tail tail-ready)
stalls=(changed changed-commit changed-after-facts changed-after-commit changed-while-rebasing committed-while-rebasing changed-after-rebase
  changed-after-landing changed-after-record amended-commit amended-rebase)
case "${1:-all}" in
  all) chosen=("${finishes[@]}" "${stalls[@]}") ;;
  stalls) chosen=(uninterrupted "${stalls[@]}") ;;
  *) chosen=("$@") ;;
esac
for one in "${chosen[@]}"; do declare -F "case_${one//-/_}" >/dev/null || fail "no case $one"; done
# Four at a time: every case has a repository of its own.
failures=0
for (( first = 0; first < ${#chosen[@]}; first += 4 )); do
  batch=()
  for (( n = first; n < first + 4 && n < ${#chosen[@]}; n++ )); do batch+=("${chosen[n]}"); done
  for one in "${batch[@]}"; do
    ( trap - EXIT; if ( "case_${one//-/_}" ) >"$scratch/$one.result" 2>&1; then printf 'ok: %s\n' "$one" >"$scratch/$one.result"; touch "$scratch/$one.ok"; fi ) &
  done
  wait
  for one in "${batch[@]}"; do cat "$scratch/$one.result"; [[ -e "$scratch/$one.ok" ]] || failures=$((failures + 1)); done
done
(( failures == 0 )) || { printf 'FAIL: 498-interrupted-landing-finishes: %s of %s cases failed\n' "$failures" "${#chosen[@]}" >&2; exit 1; }
# AUTOMETTA-CONTRACT-END

printf 'PASS: an interrupted landing finishes, and a changed tree still stalls\n'
