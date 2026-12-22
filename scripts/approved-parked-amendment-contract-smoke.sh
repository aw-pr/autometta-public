#!/usr/bin/env bash
# Frozen contract for stage card 365. The operator's yes to a parked referee
# amendment is recorded by one verb, bound to the ruling it approves, and
# sends the unchanged candidate to a fresh verifier through reassess.
#
# Usage: approved-parked-amendment-contract-smoke.sh [case ... | refuse-NAME ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT
wanted=("$@")
set --

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/365-approved-parked-amendment-is-reverified.md
# Only the fixture is historical. It sources the candidate's controller, runs
# a stub referee and leaves its ruling collected by the candidate's code.
git -C "$root" show bd5202ad265d580755ceeb9cdc64997d4b9ae4c1:scripts/referee-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$outer/fixture.sh"
# shellcheck disable=SC1091
source "$outer/fixture.sh"
trap 'cleanup; rm -rf "$outer"' EXIT
fail() { printf 'FAIL: 365-approved-parked-amendment: %s\n' "$1" >&2; exit 1; }
unset CODEX_THREAD_ID CLAUDE_CODE_SESSION_ID
note='NOTE-operator: yes, probe sixteen samples'
reading='{"evidence":"EVIDENCE-sixteen","amendment":{"criterion":"1","reads_now":"Show the result.","reads_after":"READS-AFTER show the result at sixteen samples"}}'

# A stage whose referee proposed READING under park authority.
parked() {
  fixture "$sol" "${1-- **Amendment authority:** park}"
  [[ -n "${1-x}" ]] || yq -i '.amendment_authority = "park"' "$yaml"
  ruling amend "${2:-$reading}"
  rule
  [[ "$collected_rc" == 3 ]] || die "fixture: the ruling was not parked (exit $collected_rc)"
  proposed="$(git -C "$repo" rev-parse dev)"
  cp "$card" "$scratch/$case_name/card.proposed"
  decision="$repo/state/uat/$stage/referee/1/decision.json"
}
approve() {
  rc=0
  ctl approve-amendment "$repo" "$stage" "${1:-1}" --note "${2-$note}" >"$scratch/$case_name/approve.out" 2>"$scratch/$case_name/approve.err" || rc=$?
}
approved() {
  approve
  [[ "$rc" == 0 ]] || die "approve-amendment exited $rc on a parked amendment: $(tail -n 1 "$scratch/$case_name/approve.err")"
  [[ "$(tail -n 1 "$scratch/$case_name/approve.out")" == "$decision" && -s "$decision" ]] || die "approve-amendment did not print the decision it wrote"
}
reassess() { rc=0; ctl reassess "$repo" "$stage" "$decision" >"$scratch/$case_name/reassess.out" 2>&1 || rc=$?; }
held() {
  reassess
  [[ "$rc" == 3 && "$(field .status)" == verifier_failed && "$(field '.reassessment // "none"')" == none ]] || die "$1: reassess exited $rc and left the stage $(field .status)"
}
armed() {
  reassess
  [[ "$rc" == 0 ]] || die "reassess refused the approved amendment: $(tail -n 1 "$scratch/$case_name/reassess.out")"
  [[ "$(field .status)" == in_progress && "$(field .reassessment.candidate)" == "$wip" && "$(field .verifier_attempts)" == 1 ]] ||
    die "reassess did not send the unchanged candidate to a fresh verifier"
}
# Everything an approval may touch, and everything it must not.
picture() {
  row_without '^$'
  gates
  git -C "$repo" rev-parse dev
  git -C "$repo" status --porcelain
  git -C "$repo" for-each-ref
  git -C "$work" rev-parse HEAD
  git -C "$work" status --porcelain
  shasum -a 256 "$card" "$flags" "$verdict" 2>&1 || true
  ls -A "$repo/state/uat/$stage/referee/1"
  captures
}

approve_checks() {
  local before
  before="$(row_without '^$')$(gates)"
  approved
  [[ "$(row_without '^$')$(gates)" == "$before" && "$(captures)" == 1 ]] || die "the approval changed the stage record or a budget gate, or started an agent"
  [[ "$(git -C "$repo" rev-parse "dev^")" == "$proposed" && "$(git -C "$repo" diff --name-only "$proposed" dev)" == "stage-cards/$stage.md" &&
     -z "$(git -C "$repo" status --porcelain)" ]] || die "the approval is not one commit changing only the card"
  python3 - "$scratch/$case_name/card.proposed" "$card" "$note" <<'PY' || die "the card is not the proposed card with the approval appended"
import sys
before, after = (open(p).read() for p in sys.argv[1:3])
tail = after[len(before):]
if not after.startswith(before):
    sys.exit("existing card text changed")
for want in (sys.argv[3], "READS-AFTER", "approved"):
    if want not in tail:
        sys.exit("approval omits " + want)
if "The referee decided this reading" in tail:
    sys.exit("approval credits the referee")
PY
  [[ "$(git -C "$work" rev-parse HEAD)" == "$wip" && -z "$(git -C "$work" status --porcelain -- . ':(exclude)state')" ]] || die "the approval moved the candidate"
  jq -e --arg c "$wip" '.route == "evidence" and .candidate == $c' "$decision" >/dev/null || die "the decision does not offer the preserved candidate"
  ctl referee-flags "$repo" | jq -se --arg s "$stage" --arg n "$note" --arg d "$old_digest" 'length == 1 and (.[0] |
    .stage_id == $s and .kind == "amend" and .meaning_changed == true and .old_digest == $d and .new_digest == $d and (tostring | contains($n)))' >/dev/null ||
    die "referee-flags does not list the approved amendment with the operator's note"
  ctl journal "$repo" | jq -se 'map(select(.verb == "approve-amendment")) as $d | any(.[]; .phase == "outcome" and .result == "acted" and .decision_id == $d[0].decision_id)' >/dev/null ||
    die "the approval is not journalled"
  armed
  python3 -c 'import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]); import reassessment as r; print(r.verifier_context(Path(sys.argv[2]), sys.argv[3]))' \
    "$root/scripts/lib" "$repo" "$stage" >"$scratch/$case_name/context.out" || die "verifier_context failed"
  local want
  for want in READS-AFTER "$note" EVIDENCE-sixteen Objective; do
    grep -qF -- "$want" "$scratch/$case_name/context.out" || die "the verifier is not told $want"
  done
}
case_card() { parked; approve_checks; }
case_run() { parked ''; approve_checks; }
# The approval is only as good as its flag and its card entry.
case_bound() {
  parked; approved
  local approval
  approval="$(git -C "$repo" rev-parse dev)"
  cp "$flags" "$scratch/flags.kept"
  : >"$flags"; held "no flag"
  sed 's/NOTE-operator/NOTE-altered/' "$scratch/flags.kept" >"$flags"; held "altered flag"
  cp "$scratch/flags.kept" "$flags"
  git -C "$repo" reset -q --hard "$proposed"; held "no card entry"
  git -C "$repo" reset -q --hard "$approval"
  armed
}
case_limits() {
  parked; approved
  cp "$repo/state/budget.json" "$scratch/budget.kept"
  jq '.halted = true | .halt_reason = "token-cap"' "$scratch/budget.kept" >"$repo/state/budget.json"; held "halted repo"
  cp "$scratch/budget.kept" "$repo/state/budget.json"
  set_field '.verifier_attempt_cap = 1 | .verifier_attempt_cap_reason = "fixture"'; held "spent verifier allowance"
  set_field 'del(.verifier_attempt_cap, .verifier_attempt_cap_reason)'
  armed
}
case_refuse() {
  local IFS=$' \n\t'
  local i before sleeper n round
  for i in ${1:-round note park test decided ruling criterion dirty candidate verdict tree claim live loop done twice}; do
    case_name="refuse-$i"; mkdir -p "$scratch/$case_name"; round=1 n="$note"
    case "$i" in
      park) fixture; ruling park '{"park":{"decision":"D","recommended":"R"}}'; rule; decision=none ;;
      test) replacement_reading="$(jq -c ". + $amend" <<<"$proofs")"
            fixture "$sol" '- **Amendment authority:** park'; replacement '[[ "$(head -n 1 output)" == impl* ]]'
            ruling amend "$replacement_reading"; rule ;;
      decided) fixture; ruling amend "$reading"; rule
               [[ "$collected_rc" == 0 ]] || die "fixture: the referee's own amendment was not applied" ;;
      *) parked ;;
    esac
    case "$i" in
      round) round=2 ;;
      note) n='  ' ;;
      ruling) sed -i.bak 's/at sixteen samples/at any count/' "$RULING_DST"; rm "$RULING_DST.bak" ;;
      criterion) sed -i.bak 's/^1. Show the result\.$/1. Show anything./' "$card"; rm "$card.bak"; git -C "$repo" commit -qam reworded ;;
      dirty) printf 'draft\n' >>"$card" ;;
      candidate) git -C "$repo" branch -qf "wip/$stage-attempt-1" "$base" ;;
      verdict) jq '.criteria[0].evidence = "other"' "$verdict" >"$scratch/v" && mv "$scratch/v" "$verdict" ;;
      tree) printf 'true\n' >"$work/check.sh" ;;
      claim) ctl recovery-plan "$repo" "$stage" >"$scratch/form.json"
             AUTOMETTA_REPAIR_SESSION=bob ctl repair-activity "$repo" "$stage" claim "$scratch/form.json" Bob >/dev/null ;;
      live) sleep 60 & sleeper=$!; printf '%s\n' "$sleeper" >>"$REF_PIDS"; set_field ".verifier_pid = $sleeper" ;;
      loop) set_field '.fix_loop = {"state":"open"}' ;;
      done) set_field '.status = "completed"' ;;
      twice) approved ;;
    esac
    before="$(picture)"
    approve "$round" "$n"
    [[ "$rc" == "$([[ "$i" == note ]] && echo 2 || echo 3)" ]] || die "$i: approve-amendment exited $rc"
    [[ "$i" == note || -s "$scratch/$case_name/approve.err" ]] || die "$i: the refusal gives no reason"
    [[ "$(picture)" == "$before" ]] || die "$i: the refused approval changed something"
  done
}
# A card commit that fails leaves no half approval behind.
case_hook() {
  parked
  mkdir -p "$repo/.git/hooks"
  printf '#!/bin/sh\nexit 1\n' >"$repo/.git/hooks/pre-commit"; chmod +x "$repo/.git/hooks/pre-commit"
  local before; before="$(picture)"
  approve
  [[ "$rc" != 0 && "$rc" != 2 && "$(picture)" == "$before" ]] || die "a failed card commit left part of the approval behind (exit $rc)"
  rm "$repo/.git/hooks/pre-commit"
  approved; armed
}
# Control. A parked amendment dressed up as the referee's own, with its card
# section, its flag and its decision, is still refused.
case_forged() {
  parked
  git -C "$repo" reset -q --hard "$base"
  python3 - "$repo" "$stage" "$card" "$old_digest" "$wip" "$(ctl recovery-plan "$repo" "$stage")" <<'PY'
import json, pathlib, sys
repo, stage, card, digest, wip, plan = sys.argv[1:]
folder = f"state/uat/{stage}/referee/1"
ruling = json.loads((pathlib.Path(repo) / folder / "ruling.json").read_text())
after = ruling["amendment"]["reads_after"]
path = pathlib.Path(card)
path.write_text(path.read_text() + "\n" + "\n".join(["## Referee ruling", "", "Round 1 (amend).", "Criteria: 1", "Reason: " + ruling["reason"],
    "Previous digest: " + digest, "Current digest: " + digest, f"Ruling: {folder}/ruling.json", "Criterion: 1", "Reads now: Show the result.",
    "Reads after: " + after, "The referee decided this reading and flagged it for the operator."]) + "\n")
plan = json.loads(plan)
plan.update(route="evidence", candidate=wip, diagnosis=ruling["reason"], evidence=folder + "/evidence.md",
            referee=dict(round=1, kind="amend", ruling=folder + "/ruling.json", old_digest=digest, new_digest=digest, reads_after=after))
root = pathlib.Path(repo)
(root / folder / "evidence.md").write_text(ruling["evidence"] + "\n")
(root / folder / "decision.json").write_text(json.dumps(plan))
(root / "state/referee-flags.jsonl").write_text(json.dumps(dict(at="2026-01-02T00:00:00Z", stage_id=stage, round=1, kind="amend", criteria=["1"],
    old_digest=digest, new_digest=digest, meaning_changed=True, candidate=wip, ruling=folder + "/ruling.json")) + "\n")
PY
  git -C "$repo" commit -qam forged
  held forged
  grep -qF 'unapproved referee amendment' "$scratch/$case_name/reassess.out" || die "refused for another reason: $(tail -n 1 "$scratch/$case_name/reassess.out")"
}

(( ${#wanted[@]} > 0 )) || wanted=(card run bound limits refuse hook forged)
reasons=()
for name in "${wanted[@]}"; do
  only_one=""
  [[ "$name" != refuse-* ]] || only_one="${name#refuse-}"
  declare -F "case_${name%%-*}" >/dev/null || fail "no such case: $name"
  rm -rf "$REF_CAPTURE"; mkdir -p "$REF_CAPTURE" "$scratch/$name"
  set +e
  ( set -e; case_name="$name"; "case_${name%%-*}" "$only_one" ) >"$scratch/$name.out" 2>"$scratch/$name.err"
  status=$?
  set -e
  (( status == 0 )) || reasons+=("$name: $(grep -v '^[[:space:]]*$' "$scratch/$name.err" | tail -n 1 || true)")
done
(( ${#reasons[@]} == 0 )) || fail "$(printf '%s; ' "${reasons[@]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 365-approved-parked-amendment (%s cases)\n' "${#wanted[@]}"
