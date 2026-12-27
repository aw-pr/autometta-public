#!/usr/bin/env bash
# Frozen contract for stage card 335. scripts/escalations.sh census --days N
# prints one tab-separated line per processed escalation whose id timestamp
# falls in the last N days: kind, repo, headline, id and the proposal ids its
# ack note names. Malformed files are reported, not skipped. The weekly
# review skill uses the verb instead of its inline loop. Offline: fixture
# escalations in a temporary controller home, never the operator's.
#
# Usage: escalations-census-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export AUTOMETTA_ESCALATIONS="$scratch/escalations" AUTOMETTA_NOTIFY=0
export HOME="$scratch/user-home" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$AUTOMETTA_HOME" "$HOME"

fail() { printf 'FAIL: 335-escalations-census: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/335-escalations-census.md
stamp_ago() { # hours
  python3 -c 'import datetime as d, sys; print((d.datetime.now(d.timezone.utc) - d.timedelta(hours=float(sys.argv[1]))).strftime("%Y%m%dT%H%M%SZ"))' "$1"
}
write_esc() { # folder id front-matter-lines body
  mkdir -p "$1"
  printf -- '---\n%s\n---\n\n%s\n' "$3" "$4" >"$1/$2.md"
}
# Processed fixtures, by age:
#   A 24h   stalled, quoted repo, ack note names two ids, one twice.
#   B 36h   halted, a proposal id in the body but not in the ack note.
#   C 72h   verifier_failed, empty ack note.
#   D 96h   failed, unquoted front matter values, never acked.
#   E 240h  stalled, outside a seven-day window.
#   F 480h  no front matter at all, outside every window used below.
# Pending: P 24h, never counted.
build_fixture() {
  rm -rf "$AUTOMETTA_ESCALATIONS"
  local processed="$AUTOMETTA_ESCALATIONS/processed" pending="$AUTOMETTA_ESCALATIONS/pending"
  id_a="$(stamp_ago 24)-promo-flow-98-render-stalled"
  id_b="$(stamp_ago 36)-autometta-run-halted"
  id_c="$(stamp_ago 72)-autometta-12-export-verifier_failed"
  id_d="$(stamp_ago 96)-old-repo-7-legacy-failed"
  id_e="$(stamp_ago 240)-promo-flow-90-old-stalled"
  id_f="$(stamp_ago 480)-broken-run-halted"
  id_p="$(stamp_ago 24)-promo-flow-99-pending-stalled"
  write_esc "$processed" "$id_a" $'repo: "/work/repos/promo-flow"\nstage: "98-render"\nkind: "stalled"\ncreated: "2026-12-17T09:00:00Z"' \
    $'Stage 98-render entered stalled\n\nAttempt: 1 of 10, 9 left\n\nacked: 2026-12-17T10:00:00Z\nrequeued after P-20261214-aea4; see also P-20261213-946a and P-20261214-aea4'
  write_esc "$processed" "$id_b" $'repo: "/work/repos/autometta"\nstage: ""\nkind: "halted"\ncreated: "2026-12-16T21:00:00Z"' \
    $'Repo halted: token-cap\n\nDetail mentions P-20261201-abcd.\n\nacked: 2026-12-16T22:00:00Z\ncap as agreed'
  write_esc "$processed" "$id_c" $'repo: "/work/repos/autometta/"\nstage: "12-export"\nkind: "verifier_failed"\ncreated: "2026-12-15T09:00:00Z"' \
    $'Stage 12-export entered verifier_failed\n\nacked: 2026-12-15T10:00:00Z\n'
  write_esc "$processed" "$id_d" $'repo: /work/repos/old-repo\nstage: 7-legacy\nkind: failed\ncreated: 2026-12-14T09:00:00Z' \
    $'Stage 7-legacy entered failed'
  write_esc "$processed" "$id_e" $'repo: "/work/repos/promo-flow"\nstage: "90-old"\nkind: "stalled"\ncreated: "2026-12-08T09:00:00Z"' \
    $'Stage 90-old entered stalled\n\nacked: 2026-12-08T10:00:00Z\nP-20261208-eeee'
  mkdir -p "$processed"
  printf 'no front matter here\n' >"$processed/$id_f.md"
  write_esc "$pending" "$id_p" $'repo: "/work/repos/promo-flow"\nstage: "99-pending"\nkind: "stalled"\ncreated: "2026-12-17T09:00:00Z"' \
    $'Stage 99-pending entered stalled'
}

T=$'\t'
row_a() { printf '%s\n' "stalled${T}promo-flow${T}Stage 98-render entered stalled${T}${id_a}${T}P-20261214-aea4,P-20261213-946a"; }
row_b() { printf '%s\n' "halted${T}autometta${T}Repo halted: token-cap${T}${id_b}${T}-"; }
row_c() { printf '%s\n' "verifier_failed${T}autometta${T}Stage 12-export entered verifier_failed${T}${id_c}${T}-"; }
row_d() { printf '%s\n' "failed${T}old-repo${T}Stage 7-legacy entered failed${T}${id_d}${T}-"; }
row_e() { printf '%s\n' "stalled${T}promo-flow${T}Stage 90-old entered stalled${T}${id_e}${T}P-20261208-eeee"; }

census() { # days... ; sets out, err, rc
  rc=0
  "$root/scripts/escalations.sh" census "$@" >"$scratch/out" 2>"$scratch/err" || rc=$?
  out="$(cat "$scratch/out")"
  err="$(cat "$scratch/err")"
}
expect() { # label want
  [[ "$out" == "$2" ]] || {
    diff <(printf '%s\n' "$2") <(printf '%s\n' "$out") >"$scratch/diff" || true
    fail "$1: output differs; first difference: $(sed -n '1,4p' "$scratch/diff" | tr '\n\t' '|>')"
  }
}

case_rows() {
  build_fixture
  census --days 7
  [[ "$rc" == 0 ]] || fail "rows: exit $rc, stderr [$err]"
  [[ -z "$err" ]] || fail "rows: unexpected stderr [$err]"
  expect "rows (seven days, sorted by line)" "$(row_d; row_b; row_a; row_c)"
}

case_ack_note() {
  build_fixture
  census --days 7
  grep -qxF -- "$(row_a)" <<<"$out" || fail "ack_note: ids in the ack note are not listed once each in order of first mention"
  grep -qxF -- "$(row_b)" <<<"$out" || fail "ack_note: a proposal id in the body but not the ack note was counted"
  grep -qxF -- "$(row_d)" <<<"$out" || fail "ack_note: a never-acked escalation is not shown with -"
}

case_window() {
  build_fixture
  census --days 2
  [[ "$rc" == 0 ]] || fail "window: --days 2 exit $rc, stderr [$err]"
  expect "window (two days)" "$(row_b; row_a)"
  census --days 30
  [[ "$rc" == 1 ]] || fail "window: --days 30 reaches the malformed file F and must exit 1, got $rc"
  expect "window (thirty days)" "$(row_d; row_b; row_e; row_a; row_c)"
  grep -qF "$id_p" <<<"$out" && fail "window: a pending escalation was counted"
  true
}

case_home() {
  build_fixture
  local moved="$AUTOMETTA_HOME/escalations"
  rm -rf "$moved"
  mv "$AUTOMETTA_ESCALATIONS" "$moved"
  rc=0
  env -u AUTOMETTA_ESCALATIONS "$root/scripts/escalations.sh" census --days 2 >"$scratch/out" 2>"$scratch/err" || rc=$?
  out="$(cat "$scratch/out")"
  [[ "$rc" == 0 ]] || fail "home: exit $rc reading AUTOMETTA_HOME/escalations"
  expect "home (AUTOMETTA_HOME/escalations without the override)" "$(row_b; row_a)"
  mv "$moved" "$AUTOMETTA_ESCALATIONS"
}

case_empty() {
  rm -rf "$AUTOMETTA_ESCALATIONS"
  census --days 7
  [[ "$rc" == 0 && -z "$out" && -z "$err" ]] || fail "empty: no escalations folder gave exit $rc, out [$out], err [$err]"
  mkdir -p "$AUTOMETTA_ESCALATIONS/processed" "$AUTOMETTA_ESCALATIONS/pending"
  census --days 7
  [[ "$rc" == 0 && -z "$out" && -z "$err" ]] || fail "empty: an empty processed folder gave exit $rc, out [$out], err [$err]"
  build_fixture
  rm -f "$AUTOMETTA_ESCALATIONS/processed/$id_a.md" "$AUTOMETTA_ESCALATIONS/processed/$id_b.md" \
    "$AUTOMETTA_ESCALATIONS/processed/$id_f.md"
  census --days 2
  [[ "$rc" == 0 && -z "$out" ]] || fail "empty: a window holding no processed escalation gave exit $rc, out [$out]"
}

case_malformed() {
  build_fixture
  local processed="$AUTOMETTA_ESCALATIONS/processed" id_g id_h id_i id
  id_g="$(stamp_ago 30)-autometta-20-nofront-stalled"
  id_h="$(stamp_ago 30)-autometta-21-nokind-stalled"
  id_i="$(stamp_ago 30)-autometta-22-nohead-stalled"
  printf 'Stage 20 entered stalled\n' >"$processed/$id_g.md"
  write_esc "$processed" "$id_h" $'repo: "/work/repos/autometta"\nstage: "21-nokind"' $'Stage 21 entered stalled'
  printf -- '---\nrepo: "/work/repos/autometta"\nkind: "stalled"\n---\n\n\n' >"$processed/$id_i.md"
  printf 'stray notes\n' >"$processed/notes.md"
  local id_j id_k id_l
  id_j="$(stamp_ago 30)-autometta-23-badjson-stalled"
  id_k="$(stamp_ago 30)-autometta-24-twokinds-stalled"
  id_l="20261399T250000Z-autometta-25-baddate-stalled"
  write_esc "$processed" "$id_j" $'repo: "/work/repos/autometta"\nkind: "stalled' $'Stage 23 entered stalled'
  write_esc "$processed" "$id_k" $'repo: "/work/repos/autometta"\nkind: "stalled"\nkind: "failed"' $'Stage 24 entered stalled'
  write_esc "$processed" "$id_l" $'repo: "/work/repos/autometta"\nkind: "stalled"' $'Stage 25 entered stalled'
  census --days 7
  [[ "$rc" == 1 ]] || fail "malformed: exit $rc, expected 1"
  expect "malformed (valid rows still printed)" "$(row_d; row_b; row_a; row_c)"
  for id in "$id_g" "$id_h" "$id_i" notes "$id_j" "$id_k" "$id_l"; do
    grep -q "^census: malformed $id" <<<"$err" || fail "malformed: stderr does not report [$id]: [$err]"
  done
  [[ "$(grep -c '^census: malformed ' <<<"$err")" == 7 ]] || fail "malformed: expected exactly 7 reports, stderr [$err]"
  grep -qF "$id_f" <<<"$err" && fail "malformed: a malformed file outside the window was reported"
  true
}

case_tabs() {
  build_fixture
  local id_t="$(stamp_ago 30)-tab-repo-31-tabs-stalled" line
  write_esc "$AUTOMETTA_ESCALATIONS/processed" "$id_t" $'repo: "/work/repos/tab\\trepo"\nkind: "stal\\tled"' $'Stage 31\tentered stalled'
  census --days 7
  [[ "$rc" == 0 ]] || fail "tabs: exit $rc, stderr [$err]"
  grep -qxF -- "stal led${T}tab repo${T}Stage 31 entered stalled${T}${id_t}${T}-" <<<"$out" \
    || fail "tabs: a tab in kind, repo or headline is not written as one space: [$(grep -F "$id_t" <<<"$out" | tr '\t' '>')]"
  while IFS= read -r line; do
    [[ "$(awk -F'\t' '{ print NF }' <<<"$line")" == 5 ]] || fail "tabs: a row does not have exactly five fields: [${line//$T/>}]"
  done <<<"$out"
}

case_usage() {
  build_fixture
  local args
  for args in "" "--days" "--days${T}0" "--days${T}abc" "--days${T}-3" "--weeks${T}1" \
    "--days${T}10000" "--days${T}+3" "--days${T}7${T}extra"; do
    rc=0
    # shellcheck disable=SC2086
    "$root/scripts/escalations.sh" census $args >"$scratch/out" 2>"$scratch/err" || rc=$?
    [[ "$rc" == 2 ]] || fail "usage: census [${args//$T/ }] exit $rc, expected 2"
    [[ ! -s "$scratch/out" ]] || fail "usage: census [${args//$T/ }] printed to stdout"
    grep -qF 'census' "$scratch/err" || fail "usage: census [${args//$T/ }] printed no usage line naming census"
  done
  rc=0
  "$root/scripts/escalations.sh" bogus >/dev/null 2>"$scratch/err" || rc=$?
  [[ "$rc" == 2 ]] || fail "usage: an unknown verb exit $rc, expected 2"
  grep -qF 'census' "$scratch/err" || fail "usage: the usage line does not name census"
}

case_read_only() {
  build_fixture
  local before after
  before="$(cd "$AUTOMETTA_ESCALATIONS" && find . -type f | LC_ALL=C sort | xargs shasum -a 256)"
  local tree_before tree_after
  tree_before="$(cd "$AUTOMETTA_ESCALATIONS" && find . | LC_ALL=C sort)"
  census --days 30
  after="$(cd "$AUTOMETTA_ESCALATIONS" && find . -type f | LC_ALL=C sort | xargs shasum -a 256)"
  tree_after="$(cd "$AUTOMETTA_ESCALATIONS" && find . | LC_ALL=C sort)"
  [[ -n "$before" && "$before" == "$after" ]] || fail "read_only: census changed the escalations folder"
  [[ -n "$tree_before" && "$tree_before" == "$tree_after" ]] || fail "read_only: census created or removed a file or directory under the escalations folder"
}

case_regress_verbs() {
  build_fixture
  local listed
  listed="$("$root/scripts/escalations.sh" list)"
  [[ "$listed" == "$id_p" ]] || fail "regress_verbs: list printed [$listed]"
  "$root/scripts/escalations.sh" ack "$id_p" "noted P-20261218-0001" || fail "regress_verbs: ack failed"
  census --days 2
  grep -qF "${id_p}${T}P-20261218-0001" <<<"$out" || fail "regress_verbs: an escalation acked by the verb is not in the census with its note's id: [$out]"
}

case_skill() {
  local skill="$root/skills/autometta-weekly-review/SKILL.md" step
  step="$(awk '/^1\. \*\*Commit, lift, census, then list\.\*\*/ { on = 1 } on && /^2\. / { exit } on { print }' "$skill")"
  [[ -n "$step" ]] || fail "skill: procedure step 1 not found in the weekly review skill"
  grep -qF 'scripts/escalations.sh census --days 7' <<<"$step" || fail "skill: step 1 does not run scripts/escalations.sh census --days 7"
  grep -qF 'escalations/processed/*.md' "$skill" && fail "skill: the inline loop over processed files is still in the skill"
  grep -qF 'awk -v id=' "$skill" && fail "skill: the inline awk parser is still in the skill"
  true
}

case_docs() {
  local section
  section="$(awk '/^### Escalations$/ { on = 1; print; next } on && /^#{2,3} / { exit } on { print }' "$root/docs/tick-loop.md")"
  [[ -n "$section" ]] || fail "docs: docs/tick-loop.md has no Escalations section"
  grep -qF 'scripts/escalations.sh census --days' <<<"$section" || fail "docs: the tick-loop Escalations section does not name scripts/escalations.sh census --days"
}

cases=(rows ack-note window home empty malformed tabs usage read-only regress-verbs skill docs)
# AUTOMETTA-CONTRACT-END

selected=("${cases[@]}")
if [[ $# -gt 0 ]]; then
  selected=()
  for c in "${cases[@]}"; do [[ "$c" == "$1" ]] && selected+=("$c"); done
  [[ ${#selected[@]} -gt 0 ]] || { printf 'unknown case %s\n' "$1" >&2; exit 2; }
fi
for c in "${selected[@]}"; do "case_${c//-/_}"; done
if [[ ${#selected[@]} -eq ${#cases[@]} ]]; then
  printf 'PASS: 335-escalations-census: all %s cases\n' "${#cases[@]}"
else
  printf 'PASS: 335-escalations-census: cases %s\n' "${selected[*]}"
fi
