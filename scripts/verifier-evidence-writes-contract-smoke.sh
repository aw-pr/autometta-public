#!/usr/bin/env bash
# Frozen contract for stage card 265. The verifier prompt carries one write
# rule on every route: the verifier writes its JSON report and, where the
# dispatch names an evidence directory, independent evidence files under that
# directory, and nothing else. The directory is the stage's own
# state/uat/<stage-id>/verifier/, rendered by the harness into the per-dispatch
# block, so the cacheable prefix stays the same for every stage. A route with
# no file access says so on the same line and sends evidence to
# additional_findings instead.
#
# Every case reads a prompt as a seat receives it: the single CLI prompt from
# the real scripts/spawn-verifier.sh in dry-run mode, the Codex panellist
# prompt from the real render_panel_prompt of scripts/spawn-verifier-panel.sh
# (lifted out, because that script dispatches on load), and the SDK prompt
# from the real build_static_block and build_variable_block of
# scripts/verify-sdk.py.
#
# Usage: verifier-evidence-writes-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 265-verifier-writes-card-named-evidence: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/265-verifier-writes-card-named-evidence.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
unset AUTOMETTA_DRY_RUN AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
mkdir -p "$AUTOMETTA_HOME"

repo="$scratch/repo"
mkdir -p "$repo/stage-cards" "$repo/templates"
cp "$root/templates/verifier-prompt.md" "$repo/templates/verifier-prompt.md"
fixture_card() {  # fixture_card STAGE-ID
  printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n\n## Acceptance criteria\n\n1. The page shows the total. The verifier opens the page and saves a screenshot of it under the stage UAT directory.\n\n## Contract test\n\n- **Test file:** None\n' "$1" > "$repo/stage-cards/$1.md"
}
fixture_card 90-alpha
fixture_card 91-beta
fixture_card 92-gamma
git -C "$repo" init -q -b dev
git -C "$repo" add -A
git -C "$repo" -c user.name=fixture -c user.email=fixture@local -c core.hooksPath=/dev/null commit -q -m base

render_cli() {  # render_cli STAGE-ID: the single CLI verifier prompt
  local out="$scratch/cli-$1.txt"
  ( cd "$repo" && AUTOMETTA_DRY_RUN=1 bash "$root/scripts/spawn-verifier.sh" "$repo/stage-cards/$1.md" "$repo" ) \
    >"$out" 2>"$scratch/cli-$1.err" || fail "the CLI dry-run render for $1 failed: $(tail -n 5 "$scratch/cli-$1.err")"
  printf '%s\n' "$out"
}

render_panel() {  # render_panel STAGE-ID: the Codex panellist prompt
  local out="$scratch/panel-$1.txt"
  (
    script_dir="$root/scripts"
    PANELLIST_CODEX='GPT-6.2 Sol <gpt-6-2-sol@local>'
    PANEL_CONTRACT_CONTEXT='Fixture contract context.'
    eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/' "$root/scripts/spawn-verifier-panel.sh")"
    eval "$(awk '/^render_panel_prompt\(\) \{/,/^\}/' "$root/scripts/spawn-verifier-panel.sh")"
    render_panel_prompt "$repo/stage-cards/$1.md" "$repo" "$1" "state/verifiers/$1.panel/codex.json"
  ) >"$out" 2>"$scratch/panel-$1.err" || fail "the panel render for $1 failed: $(tail -n 5 "$scratch/panel-$1.err")"
  printf '%s\n' "$out"
}

render_sdk() {  # render_sdk STAGE-ID: static block, then the stage-specific block
  local out="$scratch/sdk-$1.txt"
  ( cd "$repo" && python3 -I - "$root/scripts/verify-sdk.py" "$1" <<'PY'
import importlib.util, sys
from pathlib import Path
path, stage = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("autometta_verify_sdk", path)
sdk = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sdk)
card = Path("stage-cards") / f"{stage}.md"
static = sdk.build_static_block()
sys.stdout.write(static)
sys.stdout.write("\n")
sys.stdout.write(sdk.build_variable_block(stage, card, [], Path(f"state/verifiers/{stage}.json")))
PY
  ) >"$out" 2>"$scratch/sdk-$1.err" || fail "the SDK render for $1 failed: $(tail -n 5 "$scratch/sdk-$1.err")"
  printf '%s\n' "$out"
}

# check FILE LABEL MODE [STAGE-ID [OTHER-STAGE-ID]]: the shared predicates.
#   dispatch STAGE OTHER  the "## This dispatch" section has exactly one
#                         Evidence directory line, naming STAGE's own directory
#                         and not OTHER's; the whole prompt has no other one
#   none STAGE            the prompt has exactly one Evidence directory line,
#                         it reads "none" and names additional_findings, and
#                         no line grants STAGE's directory
#   rule                  one write rule: a sentence ties writes to the
#                         evidence directory named in This dispatch, no
#                         sentence forbids every file but the artefact, the
#                         verifier still does not commit, and no placeholder
#                         is left unfilled
#   prefix A B            everything before "## This dispatch" is identical
check() {
  python3 -I - "$@" <<'PY'
import re, sys
path, label, mode, *args = sys.argv[1:]
text = open(path).read()

def die(message):
    print(f"{label}: {message}")
    sys.exit(1)

def evidence_lines(body):
    return [line for line in body.splitlines() if re.match(r"^- Evidence directory:", line)]

def dispatch_section(body):
    parts = re.split(r"(?m)^## This dispatch$", body)
    if len(parts) != 2:
        die("the prompt has no single '## This dispatch' section")
    section = re.split(r"(?m)^## ", parts[1], maxsplit=1)[0]
    return parts[0], section

if mode == "dispatch":
    stage, other = args
    _, section = dispatch_section(text)
    want = f"- Evidence directory: `state/uat/{stage}/verifier/`"
    lines = evidence_lines(section)
    if lines != [want]:
        die(f"This dispatch must carry exactly the line {want!r}; found {lines!r}")
    if len(evidence_lines(text)) != 1:
        die(f"the prompt carries {len(evidence_lines(text))} Evidence directory lines, want 1")
    if f"state/uat/{other}/" in text:
        die(f"the prompt for {stage} names the directory of {other}")
elif mode == "none":
    (stage,) = args
    lines = evidence_lines(text)
    if len(lines) != 1:
        die(f"want exactly one Evidence directory line, found {lines!r}")
    if not lines[0].startswith("- Evidence directory: none") or "additional_findings" not in lines[0]:
        die(f"the Evidence directory line must read none and name additional_findings: {lines[0]!r}")
    if f"state/uat/{stage}/verifier/" in text:
        die(f"a route with no file access is granted state/uat/{stage}/verifier/")
elif mode == "rule":
    # The panel and SDK routes leave <<established-facts-section>> unfilled
    # on the base; that leak predates this card and is not judged here.
    left = [m for m in re.findall(r"<<[a-z]+(?:-[a-z]+)+>>", text) if m != "<<established-facts-section>>"]
    if left:
        die(f"an unfilled placeholder is left: {left[0]}")
    flat = " ".join(text.replace("**", "").split())
    sentences = re.split(r"(?<=[.!?])\s+", flat)
    lowered = [s.lower() for s in sentences]
    blanket = [s for s in lowered
               if re.search(r"\b(do not|don't|never)\b.*\b(mutate|alter|modify|change|write|touch)\b"
                            r".*\bfiles?\b.*\boutside (the )?(verifier )?artefact path", s)
               and "evidence" not in s]
    if blanket:
        die(f"a sentence still forbids every file but the artefact: {blanket[0]!r}")
    if not any("evidence directory" in s and "this dispatch" in s and re.search(r"\bonly\b", s)
               for s in lowered):
        die("no sentence limits evidence writes to the evidence directory named in This dispatch")
    if "do not commit" not in flat.lower():
        die("the prompt no longer tells the verifier not to commit")
elif mode == "prefix":
    other_path = args[0]
    mine, _ = dispatch_section(text)
    theirs, _ = dispatch_section(open(other_path).read())
    if mine != theirs:
        die("the text before '## This dispatch' differs between two stages")
else:
    die(f"unknown mode {mode}")
PY
}
verdict() { local msg; msg="$(check "$@")" || fail "$msg"; }

if run_case cli-names-own-directory; then
  a="$(render_cli 90-alpha)"; b="$(render_cli 91-beta)"
  verdict "$a" cli-names-own-directory dispatch 90-alpha 91-beta
  verdict "$b" cli-names-own-directory dispatch 91-beta 90-alpha
fi

if run_case cli-one-write-rule; then
  a="$(render_cli 90-alpha)"
  verdict "$a" cli-one-write-rule rule
fi

if run_case cli-prefix-stable; then
  a="$(render_cli 90-alpha)"; b="$(render_cli 91-beta)"
  verdict "$a" cli-prefix-stable prefix "$b"
fi

if run_case panel-names-own-directory; then
  p="$(render_panel 92-gamma)"
  verdict "$p" panel-names-own-directory dispatch 92-gamma 90-alpha
  verdict "$p" panel-names-own-directory rule
fi

if run_case sdk-no-file-access; then
  s="$(render_sdk 90-alpha)"
  verdict "$s" sdk-no-file-access none 90-alpha
  verdict "$s" sdk-no-file-access rule
  t="$(render_sdk 91-beta)"
  [[ "$(sed -n '/^## Stage-specific context$/q;p' "$s")" == "$(sed -n '/^## Stage-specific context$/q;p' "$t")" ]] \
    || fail "sdk-no-file-access: the SDK static block differs between two stages"
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 265 verifier evidence writes\n'
