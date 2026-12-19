#!/usr/bin/env bash
set -euo pipefail
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/339-fable-default-5-2.md
# Offline contract for 339-fable-default-5-2. Usage: [case-name]. With no
# argument every case runs and any failure exits 1.
root="$(cd "$(dirname "$0")/.." && pwd -P)"
case_filter="${1:-}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
mkdir "$tmp/home" "$tmp/controller"
isolated=(env -i PATH="$PATH" HOME="$tmp/home" TMPDIR="$tmp" AUTOMETTA_HOME="$tmp/controller"
  PHAT_CONTROLLER_HOME="$tmp/controller" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null)
failed=0

resolve() { # resolve <models.sh> <identity>
  "${isolated[@]}" bash -c '. "$1"; claude_model_for_identity "$2"' _ "$1" "$2"
}

want() { # want <case> <got> <expected>
  [[ "$2" == "$3" ]] || { printf 'FAIL: 339-fable-default-5-2: %s: got [%s] want [%s]\n' "$1" "$2" "$3" >&2; return 1; }
}

case_default_is_5_2() {
  want default-is-5-2 "$("${isolated[@]}" bash -c '. "$1"; printf %s "$AUTOMETTA_MODEL_FABLE"' _ "$root/scripts/models.sh")" claude-fable-5-2 || return 1
  want default-is-5-2 "$(resolve "$root/scripts/models.sh" 'Claude Fable')" claude-fable-5-2
}

case_explicit_pins_unchanged() {
  local identity slug
  for slug in claude-fable-5-1 claude-fable-5 claude-fable-5-2; do
    identity="Claude Fable <$slug@local>"
    want "explicit-pins-unchanged $slug" "$(resolve "$root/scripts/models.sh" "$identity")" "$slug" || return 1
  done
  want explicit-pins-unchanged "$(resolve "$root/scripts/models.sh" 'Claude Fable 5.1 <claude-fable-5-1@local>')" claude-fable-5-1
}

case_other_tiers_unchanged() {
  local models="$root/scripts/models.sh"
  want other-tiers-unchanged "$(resolve "$models" 'Claude Opus')" claude-opus-5-5 || return 1
  want other-tiers-unchanged "$(resolve "$models" 'Claude Sonnet')" claude-sonnet-5-5 || return 1
  want other-tiers-unchanged "$(resolve "$models" 'Claude Haiku')" claude-haiku-4-5-20251001 || return 1
  want other-tiers-unchanged "$(resolve "$models" 'someone')" sonnet || return 1
  want other-tiers-unchanged "$("${isolated[@]}" bash -c '. "$1"; printf "%s %s" "$AUTOMETTA_MODEL_CODEX" "$AUTOMETTA_MODEL_OPUS"' _ "$models")" 'gpt-6.1-sol claude-opus-5-5'
}

case_slug_never_reads_default() {
  # The identity string is what a queued stage carries, and the slug wins
  # before the tier default is read. A copy whose Fable default is a sentinel
  # must still resolve every slugged identity to its own slug.
  local copy="$tmp/models-sentinel.sh"
  sed 's/^AUTOMETTA_MODEL_FABLE=.*/AUTOMETTA_MODEL_FABLE="claude-fable-sentinel"/' "$root/scripts/models.sh" >"$copy"
  grep -q 'claude-fable-sentinel' "$copy" || { echo "FAIL: 339-fable-default-5-2: slug-never-reads-default: no default line to replace" >&2; return 1; }
  want slug-never-reads-default "$(resolve "$copy" 'Claude Fable')" claude-fable-sentinel || return 1
  want slug-never-reads-default "$(resolve "$copy" 'Claude Fable 5.1 <claude-fable-5-1@local>')" claude-fable-5-1 || return 1
  want slug-never-reads-default "$(resolve "$copy" 'Claude Fable 5 <claude-fable-5@local>')" claude-fable-5 || return 1
  want slug-never-reads-default "$(resolve "$copy" 'Claude Fable 5.2 <claude-fable-5-2@local>')" claude-fable-5-2
}

# --- card-lint fixtures ----------------------------------------------------
lint="$root/scripts/card-lint.sh"
repo="$tmp/repo"
mkdir -p "$repo/stage-cards" "$repo/src" "$repo/tests" "$repo/docs"
git -C "$repo" init -q
printf 'echo existing\n' >"$repo/src/existing.sh"
printf '# Agents\n' >"$repo/AGENTS.md"
marker_begin="AUTOMETTA-CONTRACT-""BEGIN"
marker_end="AUTOMETTA-CONTRACT-""END"
# mkcard <id> <authored> <worker> <verifier> [<fixer> [<referee>]]; an empty authored omits the line
mkcard() {
  local id="$1" authored="$2" worker="$3" verifier="$4" fixer="${5:-}" referee="${6:-}" fixture_digest
  {
    printf '#!/usr/bin/env bash\n# %s card=stage-cards/%s.md\n' "$marker_begin" "$id"
    printf 'test "$(bash src/a.sh)" = hello\n# %s\n' "$marker_end"
  } >"$repo/tests/$id-smoke.sh"
  fixture_digest="$("$root/scripts/check-contract-test-gate.sh" print "$repo/tests/$id-smoke.sh")"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    [[ -z "$authored" ]] || printf -- '- **Authored:** %s\n' "$authored"
    printf -- '- **Orchestrator:** Claude Fable 5.1 <claude-fable-5-1@local>\n'
    printf -- '- **Worker:** %s\n- **Verifier:** %s\n' "$worker" "$verifier"
    [[ -z "$fixer" ]] || printf -- '- **Fixer:** %s\n' "$fixer"
    [[ -z "$referee" ]] || printf -- '- **Referee:** %s\n' "$referee"
    printf -- '- **Base branch:** dev\n- **Run branch:** autometta/%s\n' "$id"
    printf -- '- **Path claims:** src/a.sh, docs/a.md\n- **Pairing rationale:** cross-family fixture.\n- **Open decisions:** none\n'
    printf '\n## Surfacing concern\n\nFixture.\n\n## Objective\n\nMake `src/a.sh` print a greeting.\n\n'
    printf '## Inputs (read these in your own context)\n\n- `src/existing.sh`\n- `AGENTS.md`\n\n'
    printf '## Deliverables\n\n1. `src/a.sh`: print the greeting.\n2. `docs/a.md`: one sentence. Exit non-zero if `data.json` cannot be read.\n\n'
    printf '## Constraints\n\n- Keep the greeting short.\n\n## Acceptance criteria\n\n1. `bash tests/%s-smoke.sh` passes.\n\n' "$id"
    printf '## Contract test\n\n- **Test file:** tests/%s-smoke.sh\n- **Assertions digest:** %s\n\n' "$id" "$fixture_digest"
    printf '## Budget\n\n- **Worker wall-clock:** 10 minutes\n- **Verifier wall-clock:** 10 minutes\n\n'
    printf '## Dispatch envelope\n\nWrite `state/envelopes/%s.json`.\n' "$id"
  } >"$repo/stage-cards/$id.md"
}

CODEX='GPT-6.2 Sol <gpt-6-2-sol@local>'
SOL61='GPT-6.1 Sol <gpt-6-1-sol@local>'
OPUS='Claude Opus 5.5 <claude-opus-5-5@local>'
F51='Claude Fable 5.1 <claude-fable-5-1@local>'
F5='Claude Fable 5 <claude-fable-5@local>'
F52='Claude Fable 5.2 <claude-fable-5-2@local>'

lint_card() { # lint_card <id>: sets lint_out and lint_rc
  set +e
  lint_out="$("${isolated[@]}" bash "$lint" --strict "$repo/stage-cards/$1.md" 2>&1)"
  lint_rc=$?
  set -e
}

fable_notes() { printf '%s\n' "$lint_out" | grep -c "^card-lint: NOTE .*: fable-version: " || true; }

case_lint_notes_older_pin() {
  mkcard n-verifier 2026-12-18 "$CODEX" "$F51"
  lint_card n-verifier
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-notes-older-pin: a 5.1 Verifier carries $(fable_notes) fable-version notes: $lint_out" >&2; return 1; }
  printf '%s\n' "$lint_out" | grep -F 'fable-version' | grep -q 'Verifier' \
    || { echo "FAIL: 339-fable-default-5-2: lint-notes-older-pin: the note does not name the role: $lint_out" >&2; return 1; }
  printf '%s\n' "$lint_out" | grep -F 'fable-version' | grep -q 'claude-fable-5-2' \
    || { echo "FAIL: 339-fable-default-5-2: lint-notes-older-pin: the note does not name the current default: $lint_out" >&2; return 1; }
  printf '%s\n' "$lint_out" | grep -F 'fable-version' | grep -qi 'still honoured' \
    || { echo "FAIL: 339-fable-default-5-2: lint-notes-older-pin: the note does not say the pin is honoured: $lint_out" >&2; return 1; }
  mkcard n-worker 2026-12-18 "$F5" "$SOL61"
  lint_card n-worker
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-notes-older-pin: a Fable 5 Worker carries $(fable_notes) notes: $lint_out" >&2; return 1; }
  mkcard n-fixer 2026-12-18 "$OPUS" "$SOL61" "$F51"
  lint_card n-fixer
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-notes-older-pin: a 5.1 Fixer carries $(fable_notes) notes: $lint_out" >&2; return 1; }
}

case_lint_note_never_fails() {
  local id
  for id in n-verifier n-worker n-fixer; do
    [[ -f "$repo/stage-cards/$id.md" ]] || { mkcard n-verifier 2026-12-18 "$CODEX" "$F51"; mkcard n-worker 2026-12-18 "$F5" "$SOL61"; mkcard n-fixer 2026-12-18 "$OPUS" "$SOL61" "$F51"; }
    lint_card "$id"
    [[ "$lint_rc" == 0 ]] || { echo "FAIL: 339-fable-default-5-2: lint-note-never-fails: --strict exits $lint_rc on $id: $lint_out" >&2; return 1; }
    printf '%s\n' "$lint_out" | grep -Eq '^card-lint: OK ' \
      || { echo "FAIL: 339-fable-default-5-2: lint-note-never-fails: $id is not reported OK: $lint_out" >&2; return 1; }
    if printf '%s\n' "$lint_out" | grep -q '^card-lint: ERROR '; then
      echo "FAIL: 339-fable-default-5-2: lint-note-never-fails: $id reports an ERROR: $lint_out" >&2; return 1
    fi
    set +e; "${isolated[@]}" bash "$lint" "$repo/stage-cards/$id.md" >/dev/null 2>&1; lint_rc=$?; set -e
    [[ "$lint_rc" == 0 ]] || { echo "FAIL: 339-fable-default-5-2: lint-note-never-fails: the default mode exits $lint_rc on $id" >&2; return 1; }
  done
}

case_lint_silent_when_current() {
  mkcard q-52 2026-12-18 "$CODEX" "$F52"
  lint_card q-52
  [[ "$(fable_notes)" == 0 ]] || { echo "FAIL: 339-fable-default-5-2: lint-silent-when-current: a 5.2 pin is noted: $lint_out" >&2; return 1; }
  printf '%s\n' "$lint_out" | grep -q 'frontier-tier: Claude Fable' \
    || { echo "FAIL: 339-fable-default-5-2: lint-silent-when-current: the frontier-tier note for a 5.2 Verifier disappeared: $lint_out" >&2; return 1; }
  mkcard q-opus 2026-12-18 "$CODEX" "$OPUS"
  lint_card q-opus
  [[ "$(fable_notes)" == 0 ]] || { echo "FAIL: 339-fable-default-5-2: lint-silent-when-current: a card with no Fable pin is noted: $lint_out" >&2; return 1; }
  # The Orchestrator seat is not dispatched, and every fixture above names a
  # 5.1 Orchestrator: it must stay unnoted.
  mkcard q-orch 2026-12-18 "$F52" "$SOL61"
  lint_card q-orch
  [[ "$(fable_notes)" == 0 ]] || { echo "FAIL: 339-fable-default-5-2: lint-silent-when-current: a 5.1 Orchestrator is noted: $lint_out" >&2; return 1; }
}

case_lint_grandfathers_dated_cards() {
  mkcard g-old 2026-12-17 "$CODEX" "$F51"
  lint_card g-old
  [[ "$(fable_notes)" == 0 ]] || { echo "FAIL: 339-fable-default-5-2: lint-grandfathers-dated-cards: a card authored before 2026-12-18 is noted: $lint_out" >&2; return 1; }
  mkcard g-new 2026-12-18 "$CODEX" "$F51"
  lint_card g-new
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-grandfathers-dated-cards: a card authored on 2026-12-18 is not noted: $lint_out" >&2; return 1; }
}

case_lint_notes_referee_pin() {
  mkcard r-referee 2026-12-18 "$CODEX" "$OPUS" "" "$F51"
  lint_card r-referee
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-notes-referee-pin: a 5.1 Referee carries $(fable_notes) fable-version notes: $lint_out" >&2; return 1; }
  printf '%s\n' "$lint_out" | grep -F 'fable-version' | grep -q 'Referee' \
    || { echo "FAIL: 339-fable-default-5-2: lint-notes-referee-pin: the note does not name the Referee: $lint_out" >&2; return 1; }
}

case_lint_notes_undated_card() {
  mkcard u-missing "" "$CODEX" "$F51"
  lint_card u-missing
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-notes-undated-card: a card with no Authored line carries $(fable_notes) notes: $lint_out" >&2; return 1; }
  mkcard u-malformed "soon" "$CODEX" "$F51"
  lint_card u-malformed
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-notes-undated-card: a card with a malformed Authored line carries $(fable_notes) notes: $lint_out" >&2; return 1; }
}

case_lint_worker_fixer_duplicate_once() {
  mkcard d-same 2026-12-18 "$F51" "$SOL61" "$F51"
  lint_card d-same
  [[ "$(fable_notes)" == 1 ]] || { echo "FAIL: 339-fable-default-5-2: lint-worker-fixer-duplicate-once: a Fixer equal to the Worker carries $(fable_notes) notes: $lint_out" >&2; return 1; }
  printf '%s\n' "$lint_out" | grep -F 'fable-version' | grep -q 'Worker' \
    || { echo "FAIL: 339-fable-default-5-2: lint-worker-fixer-duplicate-once: the one note is not for the Worker: $lint_out" >&2; return 1; }
}

cases=(default_is_5_2 explicit_pins_unchanged other_tiers_unchanged slug_never_reads_default
  lint_notes_older_pin lint_note_never_fails lint_silent_when_current lint_grandfathers_dated_cards
  lint_notes_referee_pin lint_notes_undated_card lint_worker_fixer_duplicate_once)
ran=0
for name in "${cases[@]}"; do
  [[ -z "$case_filter" || "$case_filter" == "$name" ]] || continue
  ran=$((ran + 1))
  if "case_$name"; then printf 'PASS  %s\n' "$name"; else failed=1; fi
done
[[ "$ran" -gt 0 ]] || { echo "FAIL: 339-fable-default-5-2: no case named $case_filter" >&2; exit 1; }
[[ "$failed" == 0 ]] || exit 1
echo "PASS: 339-fable-default-5-2: an unversioned Fable resolves to claude-fable-5-2, explicit pins and other tiers are untouched, and card-lint notes an older Fable pin without failing the card"
# AUTOMETTA-CONTRACT-END
