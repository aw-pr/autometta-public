#!/usr/bin/env bash
# Frozen contract test for stage card 336: the proposals ledger records a
# recurrence against an open proposal as a counted evidence event that never
# changes the proposal's status, and the learning-log skill shows the run id
# form in its add template. Offline; every ledger it writes lives in a
# temporary directory, and the fixture checkout's memory/proposals.jsonl is checked
# unchanged at the end. Run one case with: $0 <case-name>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"

# Copy the working files without the live ledger or runtime state. Keep the
# cleanup trap outside the subshell whose frozen block sets its own trap.
fixture_tree="$(mktemp -d)"
trap 'rm -rf "$fixture_tree"' EXIT
(
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
cp -R "$root/bin" "$root/docs" "$root/schemas" "$root/scripts" "$root/skills" \
  "$root/templates" "$root/CLAUDE.md" "$root/MANUAL.md" "$root/README.md" "$fixture_tree/"
root="$(cd "$fixture_tree" && pwd -P)"
mkdir "$root/memory"
: >"$root/memory/proposals.jsonl"
git init -q "$root"
cd "$root" || exit 1
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/336-ledger-recurrence-event.md
fail() { echo "FAIL: 336-ledger-recurrence-event: $1: $2" >&2; exit 1; }

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/user" AUTOMETTA_HOME="$tmp/home" PHAT_CONTROLLER_HOME="$tmp/home"
export AUTOMETTA_AGENT='Fixture Recorder <fixture-recorder@local>'
unset PROPOSALS_LEDGER_PATH AUTOMETTA_ROOT
mkdir -p "$HOME" "$AUTOMETTA_HOME/subscribers" "$tmp/sample-lab/state/verifiers"
printf 'version: 1\n' >"$AUTOMETTA_HOME/config.yaml"
printf 'repo_path: "%s"\nenabled: true\n' "$tmp/sample-lab" >"$AUTOMETTA_HOME/subscribers/sample-lab.yaml"

sh="$root/scripts/proposals.sh"
skill="$root/skills/autometta-learning-log/SKILL.md"
live_ledger="$root/memory/proposals.jsonl"
file_sum() { if [[ -e "$1" ]]; then cksum <"$1"; else echo absent; fi; }
live_before="$(file_sum "$live_ledger")"

# on LEDGER ARGS...: run proposals.sh against LEDGER only.
on() { local ledger="$1"; shift; PROPOSALS_LEDGER_PATH="$ledger" "$sh" "$@"; }

new_proposal() {
  on "$1" add --title "$2" --kind script --target scripts/sample.sh \
    --change 'Fixture proposal for the recurrence contract.' --evidence 'fixture-note#1'
}

# seed LEDGER: one proposal in each status; sets p_prop p_appr p_card p_land
# p_rej p_merged p_dism. Seven proposals in all.
seed() {
  local l="$1"
  : >"$l"
  p_prop="$(new_proposal "$l" 'Fixture proposal still proposed')" || fail setup "add p_prop"
  p_appr="$(new_proposal "$l" 'Fixture proposal approved')" || fail setup "add p_appr"
  p_card="$(new_proposal "$l" 'Fixture proposal carded')" || fail setup "add p_card"
  p_land="$(new_proposal "$l" 'Fixture proposal landed')" || fail setup "add p_land"
  p_rej="$(new_proposal "$l" 'Fixture proposal rejected')" || fail setup "add p_rej"
  p_merged="$(new_proposal "$l" 'Fixture proposal merged')" || fail setup "add p_merged"
  {
    on "$l" approve "$p_appr" --note 'fixture approval'
    on "$l" approve "$p_card" --note 'fixture approval'
    on "$l" card "$p_card" --stage 50-sample-card
    on "$l" approve "$p_land" --note 'fixture approval'
    on "$l" land "$p_land" --commit abc1234
    on "$l" reject "$p_rej" --note 'fixture rejection'
    on "$l" merge "$p_merged" --into "$p_prop"
  } >/dev/null || fail setup "seeding transitions failed"
  p_dism="$(on "$l" dismiss --repo sample-lab --evidence 'fixture-note#9' --note 'outside the harness' | cut -d' ' -f1)" \
    || fail setup "dismiss failed"
  [[ "$p_dism" =~ ^P-[0-9]{8}-[0-9a-f]{4}$ ]] || fail setup "dismiss minted no id: [$p_dism]"
}

# recur_ok WHERE LEDGER ID ARGS...: the verb exits 0, prints "ID recurred" and
# appends exactly one recurred line for ID.
recur_ok() {
  local where="$1" l="$2" id="$3"; shift 3
  local before out
  before="$(grep -c . "$l")"
  out="$(on "$l" recur "$id" "$@" 2>"$tmp/err")" \
    || fail "$where" "recur on $id failed: $(head -n1 "$tmp/err")"
  [[ "$out" == "$id recurred" ]] || fail "$where" "recur on $id printed [$out], want [$id recurred]"
  [[ "$(grep -c . "$l")" == $((before + 1)) ]] || fail "$where" "recur on $id did not append exactly one line"
  tail -n1 "$l" | jq -e --arg id "$id" '.id == $id and .event == "recurred"' >/dev/null \
    || fail "$where" "the appended line is not a recurred event for $id: $(tail -n1 "$l")"
}

# refused WHERE LEDGER LABEL WANT CMD...: CMD exits non-zero (exactly WANT when
# WANT is a number) and leaves LEDGER byte-identical.
refused() {
  local where="$1" l="$2" label="$3" want="$4"; shift 4
  local before status=0
  before="$(file_sum "$l")"
  "$@" >/dev/null 2>"$tmp/err" || status=$?
  [[ $status -ne 0 ]] || fail "$where" "$label was accepted"
  [[ "$want" == any || $status -eq $want ]] || fail "$where" "$label refused with exit $status, want $want"
  [[ "$(file_sum "$l")" == "$before" ]] || fail "$where" "$label changed the ledger"
}

# row LEDGER ID: the list --status all line for ID.
row() { on "$1" list --status all | awk -F'\t' -v id="$2" '$1 == id'; }
field() { row "$1" "$2" | cut -f"$3"; }

hand_recurred() {
  printf '{"id":"%s","event":"recurred","agent":"Fixture Recorder <fixture-recorder@local>","recorded_at":"2026-12-01T09:00:00Z","evidence":["fixture-note#4"]}\n' "$1"
}

case_records_on_open() {
  local l="$tmp/records.jsonl" id
  seed "$l"
  for id in "$p_prop" "$p_appr" "$p_card"; do
    recur_ok records_on_open "$l" "$id" \
      --evidence 'fixture-note#2,state/verifiers/41-sample-stage.json#additional_findings' \
      --repo sample-lab --stage 41-sample-stage --run run-20261201-090000 --note 'Seen again in a fixture run.'
    tail -n1 "$l" | jq -e --arg id "$id" --arg agent "$AUTOMETTA_AGENT" '
        (keys == (["agent","event","evidence","id","note","recorded_at","repo","run_id","stage_id"]))
        and .agent == $agent
        and (.recorded_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"))
        and .evidence == ["fixture-note#2","state/verifiers/41-sample-stage.json#additional_findings"]
        and .repo == "sample-lab" and .stage_id == "41-sample-stage"
        and .run_id == "run-20261201-090000" and .note == "Seen again in a fixture run."' >/dev/null \
      || fail records_on_open "the recurred line for $id does not carry the given fields: $(tail -n1 "$l")"
  done
  recur_ok records_on_open "$l" "$p_prop" --evidence 'fixture-note#3'
  tail -n1 "$l" | jq -e 'keys == ["agent","event","evidence","id","recorded_at"] and .evidence == ["fixture-note#3"]' >/dev/null \
    || fail records_on_open "a recurrence with only --evidence carries other fields: $(tail -n1 "$l")"
  on "$l" lint >/dev/null 2>"$tmp/err" || fail records_on_open "the ledger with recurrences does not lint: $(head -n1 "$tmp/err")"
}

case_refuses_closed() {
  local l="$tmp/refuse.jsonl" id
  seed "$l"
  recur_ok refuses_closed "$l" "$p_prop" --evidence 'fixture-note#2'
  for id in "$p_land" "$p_rej" "$p_merged" "$p_dism" P-20000101-dead; do
    refused refuses_closed "$l" "recur on $id" 1 on "$l" recur "$id" --evidence 'fixture-note#5'
  done
  refused refuses_closed "$l" "recur without --evidence" any on "$l" recur "$p_prop"
  refused refuses_closed "$l" "recur without an agent" any \
    env -u AUTOMETTA_AGENT PROPOSALS_LEDGER_PATH="$l" "$sh" recur "$p_prop" --evidence 'fixture-note#5'
}

case_status_unchanged() {
  local l="$tmp/status.jsonl" id
  seed "$l"
  recur_ok status_unchanged "$l" "$p_prop" --evidence 'fixture-note#2' --stage 41-sample-stage
  recur_ok status_unchanged "$l" "$p_prop" --evidence 'fixture-note#3'
  recur_ok status_unchanged "$l" "$p_appr" --evidence 'fixture-note#2' --stage 41-sample-stage
  recur_ok status_unchanged "$l" "$p_card" --evidence 'fixture-note#2' --stage 41-sample-stage
  [[ "$(field "$l" "$p_prop" 2)" == proposed ]] || fail status_unchanged "a recurrence changed proposed to [$(field "$l" "$p_prop" 2)]"
  [[ "$(field "$l" "$p_appr" 2)" == approved ]] || fail status_unchanged "a recurrence changed approved to [$(field "$l" "$p_appr" 2)]"
  [[ "$(field "$l" "$p_card" 2)" == carded ]] || fail status_unchanged "a recurrence changed carded to [$(field "$l" "$p_card" 2)]"
  [[ "$(field "$l" "$p_card" 4)" == 50-sample-card ]] \
    || fail status_unchanged "a recurrence's stage replaced the card's stage: [$(field "$l" "$p_card" 4)]"
  [[ "$(field "$l" "$p_prop" 4)" == - ]] || fail status_unchanged "a recurrence's stage became the proposal's stage"
  for id in "$p_prop" "$p_appr" "$p_card"; do
    on "$l" list | cut -f1 | grep -qx "$id" || fail status_unchanged "$id left the open list after a recurrence"
  done
  on "$l" list --status proposed | cut -f1 | grep -qx "$p_prop" || fail status_unchanged "list --status proposed lost $p_prop"
  on "$l" list --status approved | cut -f1 | grep -qx "$p_prop" && fail status_unchanged "a recurrence approved $p_prop"
  on "$l" lint 2>"$tmp/err" | grep -qx 'PASS proposals ledger: 7 proposals' \
    || fail status_unchanged "lint does not count seven proposals: $(on "$l" lint 2>&1 | head -n1)"
  refused status_unchanged "$l" "card on a proposed item whose newest line is a recurrence" 1 \
    on "$l" card "$p_prop" --stage 52-sample-card
  on "$l" approve "$p_prop" --note 'fixture approval after a recurrence' >/dev/null 2>"$tmp/err" \
    || fail status_unchanged "approve after a recurrence on a proposed item was refused: $(head -n1 "$tmp/err")"
  on "$l" land "$p_card" --commit def5678 >/dev/null 2>"$tmp/err" \
    || fail status_unchanged "land after a recurrence on a carded item was refused: $(head -n1 "$tmp/err")"
  refused status_unchanged "$l" "recur on an item landed after a recurrence" 1 \
    on "$l" recur "$p_card" --evidence 'fixture-note#6'
  [[ "$(field "$l" "$p_card" 2)" == landed ]] || fail status_unchanged "landed item shows [$(field "$l" "$p_card" 2)]"
}

case_hand_lines() {
  local l="$tmp/hand.jsonl" good bad id
  seed "$l"
  good="$tmp/hand-good.jsonl"
  cp "$l" "$good"
  hand_recurred "$p_prop" >>"$good"
  hand_recurred "$p_card" >>"$good"
  PROPOSALS_LEDGER_PATH="$good" "$sh" lint >/dev/null 2>"$tmp/err" \
    || fail hand_lines "a recurred line on open items does not lint: $(head -n1 "$tmp/err")"
  printf '{"id":"%s","event":"approved","agent":"Fixture Recorder <fixture-recorder@local>","recorded_at":"2026-12-01T09:05:00Z","note":"fixture"}\n' "$p_prop" >>"$good"
  PROPOSALS_LEDGER_PATH="$good" "$sh" lint >/dev/null 2>"$tmp/err" \
    || fail hand_lines "approved after a recurred line on a proposed item does not lint: $(head -n1 "$tmp/err")"
  for id in "$p_land" "$p_rej" "$p_merged" "$p_dism" P-20000101-dead; do
    bad="$tmp/hand-bad.jsonl"
    cp "$l" "$bad"
    hand_recurred "$id" >>"$bad"
    refused hand_lines "$bad" "lint of a recurred line on $id" 1 env PROPOSALS_LEDGER_PATH="$bad" "$sh" lint
  done
  bad="$tmp/hand-bad.jsonl"
  cp "$l" "$bad"
  hand_recurred "$p_prop" >>"$bad"
  printf '{"id":"%s","event":"carded","agent":"Fixture Recorder <fixture-recorder@local>","recorded_at":"2026-12-01T09:05:00Z","stage_id":"52-sample-card"}\n' "$p_prop" >>"$bad"
  refused hand_lines "$bad" "lint of carded after a recurred line on a proposed item" 1 env PROPOSALS_LEDGER_PATH="$bad" "$sh" lint
  cp "$l" "$bad"
  printf '{"id":"%s","event":"recurred","agent":"Fixture Recorder <fixture-recorder@local>","recorded_at":"2026-12-01T09:00:00Z"}\n' "$p_prop" >>"$bad"
  refused hand_lines "$bad" "lint of a recurred line with no evidence" 1 env PROPOSALS_LEDGER_PATH="$bad" "$sh" lint
}

case_empty_evidence() {
  local l="$tmp/empty.jsonl" value
  seed "$l"
  recur_ok empty_evidence "$l" "$p_prop" --evidence 'fixture-note#2'
  for value in '' ','; do
    refused empty_evidence "$l" "recur with --evidence [$value]" any on "$l" recur "$p_prop" --evidence "$value"
  done
}

case_hand_approved() {
  local l="$tmp/approved.jsonl"
  seed "$l"
  hand_recurred "$p_appr" >>"$l"
  PROPOSALS_LEDGER_PATH="$l" "$sh" lint >/dev/null 2>"$tmp/err" \
    || fail hand_approved "a recurred line on an approved item does not lint: $(head -n1 "$tmp/err")"
  [[ "$(field "$l" "$p_appr" 2)" == approved ]] \
    || fail hand_approved "a recurred line changed approved to [$(field "$l" "$p_appr" 2)]"
}

case_weekly_review_columns() {
  local step
  step="$(awk '/^1\. \*\*Commit, lift, census, then list\.\*\*/ { on = 1 } on && /^2\. / { exit } on { print }' \
    "$root/skills/autometta-weekly-review/SKILL.md" | tr '\n' ' ' | tr -s ' ')"
  [[ -n "$step" ]] || fail weekly_review_columns "the weekly review skill has no step 1"
  grep -Eq 'Then `scripts/proposals\.sh list` prints [^.]*id, status, kind, stage,? (and )?title[^.]*recurrence count\.' <<<"$step" \
    || fail weekly_review_columns "step 1 does not name the recurrence count after the title in what list prints"
  local anchor
  for anchor in 'Chats record proposals as they go' 'continue with `scripts/proposals.sh unlifted`' \
    'Open every halt, and every kind that repeats on one repo, and read its ack note.' \
    'A cause recurring across repos is one proposal with every id as evidence.' \
    'Items already `approved` or `carded` from an earlier week are followed up in step 6 before any new decision is made.'; do
    grep -Fq "$anchor" <<<"$step" || fail weekly_review_columns "step 1 lost its text: [$anchor]"
  done
}

case_list_count() {
  local l="$tmp/count.jsonl" want
  seed "$l"
  recur_ok list_count "$l" "$p_prop" --evidence 'fixture-note#2'
  recur_ok list_count "$l" "$p_prop" --evidence 'fixture-note#3'
  recur_ok list_count "$l" "$p_appr" --evidence 'fixture-note#2'
  on "$l" list --status all | awk -F'\t' 'NF != 6 { bad = 1 } END { exit bad }' \
    || fail list_count "a list line does not have six tab-separated fields"
  [[ "$(on "$l" list --status all | grep -c .)" == 7 ]] || fail list_count "list --status all does not show seven proposals"
  want="$(printf '%s\tproposed\tscript\t-\tFixture proposal still proposed\t2' "$p_prop")"
  [[ "$(row "$l" "$p_prop")" == "$want" ]] || fail list_count "the proposed item's row is [$(row "$l" "$p_prop")], want [$want]"
  [[ "$(field "$l" "$p_appr" 6)" == 1 ]] || fail list_count "the approved item's count is [$(field "$l" "$p_appr" 6)], want 1"
  [[ "$(field "$l" "$p_card" 6)" == 0 ]] || fail list_count "the carded item's count is [$(field "$l" "$p_card" 6)], want 0"
  [[ "$(field "$l" "$p_land" 6)" == 0 ]] || fail list_count "the landed item's count is [$(field "$l" "$p_land" 6)], want 0"
}

case_show_lists_each() {
  local l="$tmp/show.jsonl" events
  seed "$l"
  recur_ok show_lists_each "$l" "$p_prop" --evidence 'fixture-note#2' --run run-20261201-090000
  recur_ok show_lists_each "$l" "$p_prop" --evidence 'fixture-note#3' --repo sample-lab
  on "$l" approve "$p_prop" --note 'fixture approval' >/dev/null || fail show_lists_each "approve failed"
  events="$(on "$l" show "$p_prop" | jq -r .event | paste -sd, -)"
  [[ "$events" == proposed,recurred,recurred,approved ]] || fail show_lists_each "show prints [$events]"
  [[ "$(on "$l" show "$p_prop" | jq -r 'select(.event == "recurred") | .evidence[0]' | paste -sd, -)" == 'fixture-note#2,fixture-note#3' ]] \
    || fail show_lists_each "show does not print each recurrence's evidence"
}

case_match_reader() {
  local l="$tmp/match.jsonl" lesson got
  : >"$l"
  lesson="$(on "$l" add --title 'Fixture lesson for chats' --kind skill --target templates/sample.md \
    --change 'Fixture lesson for the recurrence reader case.' --evidence 'fixture-note#7' --repo sample-lab \
    --advice 'Read the sample log before judging.' --capability orchestration)" || fail match_reader "add lesson failed"
  got="$(on "$l" match "$tmp/sample-lab" --role orchestrator --json | jq -r '.[].id')"
  [[ "$got" == "$lesson" ]] || fail match_reader "control: match does not return the fixture lesson: [$got]"
  hand_recurred "$lesson" >>"$l"
  got="$(on "$l" match "$tmp/sample-lab" --role orchestrator --json | jq -r '.[].id')"
  [[ "$got" == "$lesson" ]] || fail match_reader "match lost the lesson after a recurrence: [$got]"
}

case_unlifted_cites() {
  local l="$tmp/unlifted.jsonl" id
  : >"$l"
  rm -f "$tmp/sample-lab/state/verifiers/"*.json
  jq -nc '{stage_id:"41-sample-stage", ran_at:"2026-11-01T10:00:00Z",
    additional_findings:"HARNESS: the sample template misled the fixture worker."}' \
    >"$tmp/sample-lab/state/verifiers/41-sample-stage.json"
  id="$(new_proposal "$l" 'Fixture proposal still proposed')" || fail unlifted_cites "add failed"
  on "$l" unlifted | grep -q '41-sample-stage' || fail unlifted_cites "control: unlifted does not list the fixture line"
  recur_ok unlifted_cites "$l" "$id" --repo other-lab --evidence 'state/verifiers/41-sample-stage.json'
  on "$l" unlifted | grep -q '41-sample-stage' || fail unlifted_cites "a recurrence under another repo cleared the line"
  recur_ok unlifted_cites "$l" "$id" --repo sample-lab --evidence 'state/verifiers/41-sample-stage.json#additional_findings'
  [[ -z "$(on "$l" unlifted)" ]] || fail unlifted_cites "a recurrence citing the artefact did not lift its line"
}

case_keg_guard() {
  local keg="$tmp/keg" id ovr before status=0
  mkdir -p "$keg/memory"
  cp -R "$root/scripts" "$root/schemas" "$root/bin" "$keg/"
  id="$(PROPOSALS_LEDGER_PATH="$keg/memory/proposals.jsonl" "$keg/scripts/proposals.sh" add --title 'Fixture packaged proposal' \
    --kind script --target scripts/sample.sh --change 'Fixture proposal in a packaged copy.' --evidence 'fixture-note#8')" \
    || fail keg_guard "seeding the packaged copy failed"
  ovr="$tmp/keg-override.jsonl"
  cp "$keg/memory/proposals.jsonl" "$ovr"
  PROPOSALS_LEDGER_PATH="$ovr" "$keg/scripts/proposals.sh" recur "$id" --evidence 'fixture-note#2' >/dev/null 2>"$tmp/err" \
    || fail keg_guard "control: recur with PROPOSALS_LEDGER_PATH set failed in a packaged copy: $(head -n1 "$tmp/err")"
  [[ "$(grep -c . "$ovr")" == 2 ]] || fail keg_guard "control: recur did not append to the override ledger"
  before="$(file_sum "$keg/memory/proposals.jsonl")"
  "$keg/scripts/proposals.sh" recur "$id" --evidence 'fixture-note#2' >/dev/null 2>"$tmp/err" || status=$?
  [[ $status -eq 1 ]] || fail keg_guard "recur outside a checkout exited $status, want 1"
  grep -Fq refusing "$tmp/err" || fail keg_guard "recur outside a checkout did not refuse: $(head -n1 "$tmp/err")"
  [[ "$(file_sum "$keg/memory/proposals.jsonl")" == "$before" ]] || fail keg_guard "recur outside a checkout wrote its ledger"
}

case_usage_and_docs() {
  local status=0 manual
  "$sh" -h >/dev/null 2>"$tmp/usage" || status=$?
  [[ $status -eq 2 ]] || fail usage_and_docs "proposals.sh -h exited $status, want 2"
  grep -Eq 'proposals\.sh recur +<id> --evidence' "$tmp/usage" || fail usage_and_docs "proposals.sh usage does not show recur <id> --evidence"
  grep -Eq 'autometta proposals <[^>]*\|recur\|' "$root/bin/autometta" || fail usage_and_docs "bin/autometta usage does not list recur"
  manual="$(grep -F '| `autometta proposals <verb> [args]` |' "$root/MANUAL.md")"
  [[ -n "$manual" ]] || fail usage_and_docs "MANUAL.md has no autometta proposals row"
  grep -Fq '`recur`' <<<"$manual" || fail usage_and_docs "MANUAL.md proposals row does not name recur"
  awk '/^\| `recurred` \|/ && /proposed/ && /approved/ && /carded/ { found = 1 } END { exit !found }' "$root/docs/learning-log.md" \
    || fail usage_and_docs "docs/learning-log.md has no recurred row legal from proposed, approved and carded"
  grep -Fq '`recur`' "$root/docs/learning-log.md" || fail usage_and_docs "docs/learning-log.md does not name the recur verb"
  jq -e '.properties.event.enum | index("recurred")' "$root/schemas/proposals-ledger.json" >/dev/null \
    || fail usage_and_docs "the schema event enum has no recurred"
}

case_skill_recurrence() {
  local section
  section="$(awk '/^## Duplicates and recurrence/{on=1; next} on && /^## /{exit} on' "$skill")"
  [[ -n "$section" ]] || fail skill_recurrence "the skill has no Duplicates and recurrence section"
  grep -Fq 'has no event that adds evidence' <<<"$section" \
    && fail skill_recurrence "the skill still says the ledger has no event that adds evidence"
  grep -Fq 'proposals recur' <<<"$section" || fail skill_recurrence "the Duplicates and recurrence section does not show proposals recur"
}

case_skill_run_template() {
  local section template
  awk '/^```/{f = !f; next} f' "$skill" | grep -Fq -- '--run <run-id>' \
    && fail skill_run_template "a skill template still passes --run <run-id>"
  section="$(awk '/^## How to write it/{on=1; next} on && /^## /{exit} on' "$skill")"
  [[ -n "$section" ]] || fail skill_run_template "the skill has no How to write it section"
  template="$(awk '/^```/{n++; next} n == 1' <<<"$section")"
  grep -Fq 'proposals add' <<<"$template" || fail skill_run_template "the first How to write it block is not the add template"
  grep -Eq -- '--run <?run-YYYYMMDD-HHMMSS' <<<"$template" \
    || fail skill_run_template "the add template does not show --run run-YYYYMMDD-HHMMSS"
  awk '/^```/{f = !f; next} f { next }
       /^[[:space:]]*$/ || /^- / { if (item ~ /--run/ && item ~ /log id/) found = 1; item = "" }
       { item = item " " $0 }
       END { if (item ~ /--run/ && item ~ /log id/) found = 1; exit !found }' <<<"$section" \
    || fail skill_run_template "no How to write it item says a log id is not what --run takes"
}

case_live_ledger_untouched() {
  [[ "$(file_sum "$live_ledger")" == "$live_before" ]] || fail live_ledger_untouched "memory/proposals.jsonl changed during the run"
}

cases=(records_on_open refuses_closed empty_evidence status_unchanged hand_lines hand_approved list_count
  show_lists_each match_reader unlifted_cites keg_guard usage_and_docs skill_recurrence skill_run_template
  weekly_review_columns live_ledger_untouched)
if [[ $# -gt 0 ]]; then
  [[ " ${cases[*]} " == *" $1 "* ]] || fail "$1" "unknown case"
  cases=("$1" live_ledger_untouched)
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
echo "PASS: 336-ledger-recurrence-event"
)
