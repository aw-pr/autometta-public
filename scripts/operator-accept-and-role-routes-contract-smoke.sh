#!/usr/bin/env bash
# Frozen contract for stage card 366. `accept` lands a failed candidate under
# the operator's recorded waiver, and `role-routes` shows which provider every
# role of a card would use, the default referee included.
#
# Usage: operator-accept-and-role-routes-contract-smoke.sh [case ... | refuse-NAME ...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
outer="$(mktemp -d)"
trap 'rm -rf "$outer"' EXIT
wanted=("$@")
set --

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/366-operator-accept-and-referee-readiness.md
# Only the fixture is historical. It sources the candidate's controller and
# stubs the agents.
git -C "$root" show bd5202ad265d580755ceeb9cdc64997d4b9ae4c1:scripts/referee-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^all_cases=/,$d' >"$outer/fixture.sh"
# shellcheck disable=SC1091
source "$outer/fixture.sh"
trap 'cleanup; rm -rf "$outer"' EXIT
fail() { printf 'FAIL: 366-operator-accept-and-role-routes: %s\n' "$1" >&2; exit 1; }
unset CODEX_THREAD_ID CLAUDE_CODE_SESSION_ID
note='NOTE-operator: land it, the breach is mine to own'
opus='Claude Opus 5.5 <claude-opus-5-5@local>'

# Criterion 1 passed, 2 failed and 3 was not judged. The base has moved on
# since dispatch and a dependent stage waits for this one.
failed() {
  fixture
  jq '.criteria = [{id:1,verdict:"PASS",evidence:"seen"},
    {id:2,verdict:"FAIL",evidence:"process breach",failure_class:"card",defect_class:"breach",breaks:"criterion 2"},
    {id:3,verdict:"NOT JUDGED",evidence:"no seat"}]' "$verdict" >"$scratch/v" && mv "$scratch/v" "$verdict"
  yq -i '.stages += [{"id":"100-next","status":"pending","depends_on":["99-ruled"]}]' "$yaml"
  if [[ "${1:-moved}" == moved ]]; then
    printf 'other\n' >"$repo/unrelated"; git -C "$repo" add unrelated; git -C "$repo" commit -qm unrelated
  fi
  tip="$(git -C "$repo" rev-parse dev)"
}
accept() {
  rc=0
  ctl accept "$repo" "$stage" --waive "${1:-2,3}" --note "${2-$note}" >"$scratch/$case_name/accept.out" 2>"$scratch/$case_name/accept.err" || rc=$?
}
next_stage() { select_next_dispatchable_stage "$yaml" "$repo" dev 2>/dev/null; }
picture() {
  shasum -a 256 "$yaml" "$verdict" "$card" 2>&1 || true
  gates
  git -C "$repo" for-each-ref
  git -C "$repo" symbolic-ref HEAD
  git -C "$repo" status --porcelain
  git -C "$repo" worktree list --porcelain
  git -C "$work" status --porcelain 2>&1 || true
  [[ ! -e "$repo/.git/MERGE_HEAD" ]] || echo merging
  captures
}
state_errors() {
  local validator="" candidate
  for candidate in python3 "$(brew --prefix jupyterlab 2>/dev/null)/libexec/bin/python3"; do
    if "$candidate" -c 'import jsonschema, yaml' >/dev/null 2>&1; then validator="$candidate"; break; fi
  done
  [[ -n "$validator" ]] || die "no python with jsonschema and yaml to validate the state"
  "$validator" - "$root/schemas/state.yaml.json" "$yaml" <<'PY'
import json, sys, jsonschema, yaml
schema = json.load(open(sys.argv[1]))
state = yaml.safe_load(open(sys.argv[2]))
rows = [r for r in state["stages"] if r["id"] == "99-ruled"]
print(len(list(jsonschema.validators.validator_for(schema)(schema).iter_errors(dict(state, stages=rows)))))
PY
}

landed() {
  local merge errors gate
  errors="$(state_errors)"; gate="$(gates)"
  cp "$card" "$scratch/$case_name/card.before"; cp "$verdict" "$scratch/$case_name/verdict.before"
  [[ -z "$(next_stage)" ]] || die "fixture: the dependent stage was already eligible"
  accept "$1"
  [[ "$rc" == 0 ]] || die "accept exited $rc on a failed stage whose open criteria were waived: $(tail -n 1 "$scratch/$case_name/accept.err")"
  merge="$(git -C "$repo" rev-parse dev)"
  [[ "$(git -C "$repo" show -s --format=%P dev)" == "$tip $wip" ]] || die "the base is not one merge of the preserved candidate"
  [[ "$(git -C "$repo" diff --name-only "$tip" dev | sort | tr '\n' ' ')" == "output stage-cards/$stage.md " && "$(git -C "$repo" show dev:output)" == implementation ]] ||
    die "the merge holds more or less than the candidate and the card entry"
  [[ -z "$(git -C "$repo" status --porcelain)" && "$(git -C "$repo" symbolic-ref --short HEAD)" == dev ]] || die "the checkout was left dirty"
  [[ "$(git -C "$repo" show -s --format='%(trailers:key=Autometta-Operator-Waived,valueonly)' dev | tr -d ' \n' | tr ',' '\n' | sort | tr '\n' ' ')" == "2 3 " ]] ||
    die "the merge carries no Autometta-Operator-Waived trailer for criteria 2 and 3"
  python3 - "$scratch/$case_name/card.before" "$card" "$note" "$wip" <<'PY' || die "the card is not the old card with one Recovery log entry"
import re, sys
before, after = (open(p).read() for p in sys.argv[1:3])
tail = after[len(before):]
if not after.startswith(before) or not tail.startswith("\n## Recovery log\n") or re.search(r"^#{1,2} ", tail[len("\n## Recovery log\n"):], re.M):
    sys.exit("not an appended Recovery log")
for want in (*sys.argv[3:], "2", "3", "waived"):
    if want not in tail:
        sys.exit("entry omits " + want)
PY
  yq -o=json ".stages[] | select(.id == \"$stage\")" "$yaml" | jq -e --arg m "$merge" --arg w "$wip" --arg n "$note" '
    .status == "completed" and (.completed_at | type == "string") and .commit == $m and .integration.state == "merged"
    and .integration.base_branch == "dev" and .integration.head == $w and (.integration.operator_accepted
      | (.waived_criteria | sort) == ["2","3"] and .note == $n and (.accepted_at | type == "string"))' >/dev/null || die "the stage record does not show the waiver: $(field '.integration | to_json(0)')"
  [[ "$(state_errors)" == "$errors" ]] || die "the state schema rejects the accepted stage"
  cmp -s "$verdict" "$scratch/$case_name/verdict.before" || die "accept changed the FAIL verdict"
  [[ "$(gates)" == "$gate" && "$(captures)" == 0 ]] || die "accept changed a budget gate or started an agent"
  [[ ! -e "$work" ]] && ! git -C "$repo" show-ref --verify --quiet "refs/heads/autometta/$stage" || die "the run worktree or branch still stands"
  [[ "$(git -C "$repo" rev-parse "wip/$stage-attempt-1")" == "$wip" ]] || die "the preserved attempt was lost"
  [[ ! -e "$repo/state/repair-claims/$stage.json" ]] || die "the repair claim still stands"
  ctl journal "$repo" | jq -se 'map(select(.verb == "accept")) as $d | any(.[]; .phase == "outcome" and .result == "acted" and .decision_id == $d[0].decision_id)' >/dev/null ||
    die "the acceptance is not journalled"
  [[ "$(next_stage)" == 100-next ]] || die "the dependent stage is still not eligible"
}
case_land() {
  failed
  ctl recovery-plan "$repo" "$stage" >"$scratch/form.json"
  ctl repair-activity "$repo" "$stage" claim "$scratch/form.json" Alice >/dev/null
  landed 3,2
  local before; before="$(picture)"
  accept
  [[ "$rc" == 3 && "$(picture)" == "$before" ]] || die "a second accept was not refused untouched (exit $rc)"
}
# The base has not moved, so a fast-forward would hide the waiver.
case_unmoved() { failed unmoved; landed 2,3; }
case_refuse() {
  local IFS=$' \n\t'
  local i before waive n sleeper
  for i in ${1:-omitted passed unknown note stalled open live claim worktree checkout branch gone verdict receipt conflict merged order}; do
    case_name="refuse-$i"; mkdir -p "$scratch/$case_name"; waive=2,3 n="$note"
    failed
    case "$i" in
      omitted) waive=2 ;;
      passed) waive=1,2,3 ;;
      unknown) waive=2,3,9 ;;
      note) n='  ' ;;
      stalled) set_field '.status = "stalled"' ;;
      open) set_field '.fix_loop = {"state":"open"}' ;;
      live) sleep 60 & sleeper=$!; printf '%s\n' "$sleeper" >>"$REF_PIDS"; set_field ".fixer_pid = $sleeper" ;;
      claim) ctl recovery-plan "$repo" "$stage" >"$scratch/form.json"
             AUTOMETTA_REPAIR_SESSION=bob ctl repair-activity "$repo" "$stage" claim "$scratch/form.json" Bob >/dev/null ;;
      worktree) printf 'later\n' >"$work/later" ;;
      checkout) printf 'draft\n' >"$repo/unrelated" ;;
      branch) git -C "$repo" checkout -qb elsewhere ;;
      gone) set_field '.wip_commit = "0123456789012345678901234567890123456789"' ;;
      verdict) rm "$verdict" ;;
      receipt) set_field '.verifier_completed_receipt = {"dispatch":"1:2026-01-01T00:01:00Z","sha256":"0000000000000000000000000000000000000000000000000000000000000000"}' ;;
      conflict) printf 'rival\n' >"$repo/output"; git -C "$repo" add output; git -C "$repo" commit -qm rival ;;
      merged) git -C "$repo" merge -q --no-ff -m 'by hand' "$wip" ;;
      order) set_field '.lands_after = "100-next"' ;;
    esac
    before="$(picture)"
    accept "$waive" "$n"
    [[ "$rc" == "$([[ "$i" == note ]] && echo 2 || echo 3)" ]] || die "$i: accept exited $rc"
    [[ "$i" == note || -s "$scratch/$case_name/accept.err" ]] || die "$i: the refusal gives no reason"
    [[ "$(picture)" == "$before" ]] || die "$i: the refused accept changed something"
  done
}
case_hook() {
  failed
  mkdir -p "$repo/.git/hooks"
  printf '#!/bin/sh\nexit 1\n' >"$repo/.git/hooks/pre-commit"; chmod +x "$repo/.git/hooks/pre-commit"
  local before; before="$(picture)"
  accept
  [[ "$rc" != 0 && "$rc" != 2 && "$(picture)" == "$before" ]] || die "a failed commit left part of the acceptance behind (exit $rc)"
}

routes() { rc=0; ctl role-routes "$@" >"$scratch/$case_name/routes.out" 2>"$scratch/$case_name/routes.err" || rc=$?; }
shows() { # each argument: role|identity|family|source, in role order
  local IFS=';'
  printf '%s\n' "$@" | tr '|' '\t' | cmp -s - "$scratch/$case_name/routes.out" || die "role-routes printed $(tr '\t\n' '|;' <"$scratch/$case_name/routes.out"), not $*"
}
outside() { # families refused: exit 3 naming exactly these roles
  local role IFS=' '
  [[ "$rc" == 3 ]] || die "role-routes exited $rc with $* outside the allowed provider"
  for role in worker verifier fixer referee; do
    if [[ " $* " == *" $role "* ]]; then grep -qw "$role" "$scratch/$case_name/routes.err" || die "the refusal does not name the $role"
    else ! grep -qw "$role" "$scratch/$case_name/routes.err" || die "the refusal names the $role, which is allowed"; fi
  done
}
gpt_verifier() { sed -i.bak "s/^- \*\*Verifier:\*\*.*/- **Verifier:** $astra62/" "$card"; rm "$card.bak"; }
dispatched() {
  local rc=0
  referee class || rc=$?
  [[ "$rc" == 0 ]] || die "fixture: the referee was not dispatched: $(tail -n 1 "$out.err")"
  wait_referee
  [[ "$(field .referee_identity)" == "$1" ]] || die "role-routes shows $1 but dispatch used $(field .referee_identity)"
}
case_routes() {
  fixture; routes "$card"
  [[ "$rc" == 0 ]] || die "role-routes exited $rc: $(tail -n 1 "$scratch/$case_name/routes.err")"
  shows "worker|$sol|codex|card" "verifier|$opus|claude|card" "fixer|$sol|codex|default" "referee|$fable|claude|default"
  routes "$card" --only codex; outside verifier referee
  gpt_verifier; routes "$card" --only codex; outside referee
  routes "$card" --only claude; outside worker verifier fixer
  git -C "$repo" checkout -q -- "$card"
  dispatched "$fable"
  case_name=routes-claude; mkdir -p "$scratch/$case_name"; fixture "$fable"; routes "$card"
  shows "worker|$fable|claude|card" "verifier|$opus|claude|card" "fixer|$fable|claude|default" "referee|$astra|codex|default"
  rm -rf "$REF_CAPTURE"; mkdir "$REF_CAPTURE"; dispatched "$astra"
  case_name=routes-named; mkdir -p "$scratch/$case_name"; fixture "$sol" "- **Fixer:** $fable"; routes "$card"
  shows "worker|$sol|codex|card" "verifier|$opus|claude|card" "fixer|$fable|claude|card" "referee|$astra|codex|default"
  case_name=routes-named-referee; mkdir -p "$scratch/$case_name"; fixture "$sol" "- **Referee:** $opus"; routes "$card"
  shows "worker|$sol|codex|card" "verifier|$opus|claude|card" "fixer|$sol|codex|default" "referee|$opus|claude|card"
  case_name=routes-same; mkdir -p "$scratch/$case_name"; fixture "$sol" "- **Referee:** $astra"; routes "$card"
  [[ "$rc" == 3 && -s "$scratch/$case_name/routes.err" ]] || die "role-routes accepted a referee dispatch would refuse (exit $rc)"
}
# `Referee: none` keeps a provider out of the run and a dispatch parks on it.
case_parked() {
  fixture "$sol" '- **Referee:** none'; gpt_verifier; git -C "$repo" commit -qam verifier
  routes "$card" --only codex
  [[ "$rc" == 0 ]] || die "role-routes exited $rc though no role leaves codex"
  shows "worker|$sol|codex|card" "verifier|$astra62|codex|card" "fixer|$sol|codex|default" "referee|none|none|card"
  local rc=0 before; before="$(row_without '^$')"
  referee class || rc=$?
  [[ "$rc" == 3 && "$(captures)" == 0 && "$(row_without '^$')" == "$before" && ! -e "$repo/state/uat/$stage/referee" ]] || die "a card without a referee dispatched one (exit $rc)"
  result | jq -e '.status == "refused" and .next == "park" and (.reason | contains("Referee: none"))' >/dev/null || die "the refusal does not name the card line: $(result)"
}
case_guidance() {
  python3 - "$root/skills/autometta-escalations/SKILL.md" <<'PY' || die "the escalations skill does not give both operator routes"
import re, sys
text = open(sys.argv[1]).read()
def need(where, passage, *wants):
    flat = " ".join(passage.split())
    for want in wants:
        if want not in flat:
            sys.exit(f"{where} omits {want}")
park = re.search(r"^- \*\*A referee park\*\*.*?(?=^- \*\*)", text, re.M | re.S)
need("A referee park", park[0], "phat-controller approve-amendment", "--note", "reassess", "yes")
table = re.search(r"^\| Diagnosis \|.*?(?=\n\n)", text, re.M | re.S)[0]
rows = [row for row in table.splitlines() if "phat-controller accept" in row]
if len(rows) != 1:
    sys.exit("no accept row in the recovery route table")
need("accept row", rows[0], "--waive", "--note", "operator", "standing authority")
PY
}
# A chat in a dialog hears nothing, and a fleet watcher cannot answer for it.
case_attended() {
  python3 - "$root/skills/autometta-escalations/SKILL.md" <<'PY' || die "the escalations skill does not tell a chat under a fleet watcher to stay free"
import re, sys
text = open(sys.argv[1]).read()
passages = [" ".join(p.split()) for p in re.split(r"\n\s*\n", text)]
passages = [p for p in passages if "fleet watcher" in p]
if len(passages) != 1:
    sys.exit(f"{len(passages)} passages name a fleet watcher, not one")
for want in ("question dialog", "wakes", "recommendation", "escalation", "ceilings", "without asking"):
    if want not in passages[0]:
        sys.exit("the fleet watcher passage omits " + want)
PY
}

(( ${#wanted[@]} > 0 )) || wanted=(land unmoved refuse hook routes parked guidance attended)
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
printf 'PASS: 366-operator-accept-and-role-routes (%s cases)\n' "${#wanted[@]}"
