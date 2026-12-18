#!/usr/bin/env bash
# Usage: skill-wording-truth-ups-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 337-skill-wording-truth-ups: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/337-skill-wording-truth-ups.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import os
import re
import subprocess
import sys
from pathlib import Path

root = Path(sys.argv[1])
scratch = Path(sys.argv[2])
only = sys.argv[3]
CARD = "337-skill-wording-truth-ups"


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel):
    return (root / rel).read_text(encoding="utf-8")


def blocks(text):
    """Prose paragraphs, list items and table rows, each as one raw string."""
    out, current = [], []
    for line in text.splitlines():
        starts_item = bool(re.match(r"\s{0,3}(?:[-*]|\d+\.)\s", line)) or line.startswith("|") or line.startswith("#")
        if not line.strip():
            if current:
                out.append("\n".join(current))
            current = []
        elif starts_item and current:
            out.append("\n".join(current))
            current = [line]
        else:
            current.append(line)
    if current:
        out.append("\n".join(current))
    return out


def norm(block):
    return " ".join(re.sub(r"[*`]", "", block).lower().split())


def section(text, heading_start):
    lines = text.splitlines()
    for index, line in enumerate(lines):
        if line.startswith(heading_start):
            end = len(lines)
            for later in range(index + 1, len(lines)):
                if re.match(r"## ", lines[later]):
                    end = later
                    break
            return "\n".join(lines[index:end])
    raise AssertionError("missing section " + heading_start)


def one_block_with(text, label, *patterns, raw=()):
    """One block must carry every element; elements are never taken across blocks."""
    for block in blocks(text):
        flat = norm(block)
        if all(re.search(pattern, flat) for pattern in patterns) and all(token in block for token in raw):
            return flat
    missing = [p for p in patterns] + list(raw)
    raise AssertionError(f"{label}: no single paragraph, list item or row carries all of {missing}")


def case_fix_loop_amendment():
    yolo = read("skills/yolo/SKILL.md")
    one_block_with(
        yolo, "fix loop and propose-amendment",
        r"propose-amendment",
        r"fix loop",
        r"\bopen\b",
        r"run log",
        r"ledger|proposal",
        r"\bclos(?:e|ed|es)\b",
        r"(?:leav\w+|keep\w*) (?:the )?card (?:alone|unchanged|untouched)|(?:do|does|must|should)(?: not|n't) (?:append|edit|touch|change)|never append|not append|without (?:appending|editing|changing)",
    )


def case_restored_trees():
    yolo = read("skills/yolo/SKILL.md")
    one_block_with(
        yolo, "restored source trees",
        r"restor",
        r"outside",
        r"checkout",
        r"\b(?:every|any|all|no)\b",
        r"state/",
    )


EXECUTOR = r"""IFS=$' \t\n'
op-fetch() { printf '%s\0' "$@" >"$ARGV_OUT"; }
source() { :; }
"""


def run_block(block, shell, stub_lines, work):
    work.mkdir(parents=True, exist_ok=True)
    resolver = work / "resolver"
    resolver.write_text("#!/bin/sh\ncat \"$STUB_PAIRS\"\n")
    resolver.chmod(0o755)
    pairs = work / "pairs"
    pairs.write_text("".join(line + "\n" for line in stub_lines))
    (work / "cold-read-prompt.txt").write_text("prompt\n")
    text = block.replace("scripts/auth-route.sh", str(resolver))
    text = "\n".join(line for line in text.splitlines()
                     if not re.match(r"\s*(?:source|\.)\s+\S*op-refs", line))
    script = work / "block.sh"
    script.write_text(EXECUTOR + text + "\n")
    argv_out = work / "argv"
    if argv_out.exists():
        argv_out.unlink()
    env = {"PATH": os.environ["PATH"], "HOME": str(work), "STUB_PAIRS": str(pairs), "ARGV_OUT": str(argv_out)}
    done = subprocess.run([shell, str(script)], cwd=work, env=env, capture_output=True, text=True, timeout=60)
    require(done.returncode == 0, f"{shell} could not run the example: {done.stderr.strip()[:200]}")
    require(argv_out.exists(), "the example never reached op-fetch")
    argv = argv_out.read_bytes().decode().split("\0")[:-1]
    require("--" in argv, "op-fetch got no -- separator")
    return argv[:argv.index("--")]


GOOD_CONTROL = (
    'auth_pairs=()\n'
    'while IFS= read -r pair; do\n'
    '  if [ -n "$pair" ]; then auth_pairs+=("$pair"); fi\n'
    'done < <(scripts/auth-route.sh codex)\n'
    'op-fetch "${auth_pairs[@]}" -- true\n'
)
SPLIT_CONTROL = 'auth_pairs="$(scripts/auth-route.sh codex)"\nop-fetch $auth_pairs -- true\n'

SPACED = "EXAMPLE_REF=placeholder value with spaces"
OTHER = "OTHER_REF=second placeholder"
INPUTS = (
    ([SPACED], [SPACED]),
    ([SPACED, "", OTHER], [SPACED, OTHER]),
    ([], []),
)


def shells():
    found = ["bash"]
    if Path("/bin/zsh").exists():
        found.append("/bin/zsh")
    return found


def code_blocks(text):
    """Indented (four spaces) and fenced code blocks, dedented."""
    found, run, fenced = [], [], False
    for line in text.splitlines():
        if line.strip().startswith("```"):
            if fenced and run:
                found.append("\n".join(run))
            run, fenced = [], not fenced
        elif fenced:
            run.append(line)
        elif line.startswith("    "):
            run.append(line[4:])
        elif run:
            found.append("\n".join(run))
            run = []
    if run and not fenced:
        found.append("\n".join(run))
    return found


def case_auth_one_element_per_reference():
    review = read("skills/autometta-card-review/SKILL.md")
    cold = section(review, "## 3. Cold read")
    examples = [block for block in code_blocks(cold) if "op-fetch" in block]
    require(examples, "the cold-read section has no op-fetch example block")
    for shell in shells():
        for index, (given, expected) in enumerate(INPUTS):
            work = scratch / f"control-{index}"
            require(run_block(GOOD_CONTROL, shell, given, work) == expected, "the array control mishandled its input")
        if shell == "bash":
            require(run_block(SPLIT_CONTROL, shell, [SPACED], scratch / "split") != [SPACED],
                    "the executor did not see an unquoted expansion split a reference")
        for number, block in enumerate(examples):
            for index, (given, expected) in enumerate(INPUTS):
                got = run_block(block, shell, given, scratch / f"example-{number}-{index}")
                require(got == expected,
                        f"{shell}: the example passed {got!r} to op-fetch for resolver output {given!r}, not one element per nonempty line")


def case_auth_every_invocation_quoted():
    review = read("skills/autometta-card-review/SKILL.md")
    cold = section(review, "## 3. Cold read")
    invocations = []
    for block in code_blocks(cold):
        invocations += re.findall(r"op-fetch\b[^\n]*", block)
    for span in re.findall(r"`([^`\n]*op-fetch\s+\S[^`\n]*)`", cold):
        invocations.append(span[span.index("op-fetch"):])
    require(len(invocations) >= 2, "expected an op-fetch invocation for each seat in the cold-read section")
    for text in invocations:
        names = re.findall(r'"\$\{(\w+)\[@\]\}"', text)
        require(names, "an op-fetch invocation does not pass a quoted array expansion: " + text)
        rest = re.sub(r'"\$\{\w+\[@\]\}"', "", text)
        for name in names:
            require(not re.search(r"\$\{?" + name + r"\b", rest),
                    "an op-fetch invocation still expands its auth references unquoted: " + text)
        require(not re.search(r"op-fetch\s+(?:--pass\s+\S+\s+)?\$", text),
                "an op-fetch invocation expands a variable unquoted: " + text)


def case_seat_limits_not_defects():
    review = read("skills/autometta-card-review/SKILL.md")
    cold = section(review, "## 3. Cold read")
    one_block_with(
        cold, "reader seat limits",
        r"seat\W+(?:\w+\W+){0,3}read-only|read-only\W+seat",
        r"\b(?:temporary|temp)\b",
        r"\bbuild\b",
        r"\bcache\b",
        r"\b(?:port|bind)\b",
        r"base branch",
        r"\bnot (?:a )?(?:card )?defects?\b",
        r"declared flags",
        raw=("SEAT", "BLOCKERS"),
    )


def lane_cases(rel):
    text = read(rel)
    one_block_with(
        text, rel + " lane location",
        r"worktree",
        r"scratch|temporary",
        r"\b(?:never|not|outside|beside)\b",
    )
    one_block_with(
        text, rel + " commit as written",
        r"\bcommit\w*[^.]{0,60}\b(?:each|every) card\b|\b(?:each|every) card\b[^.]{0,60}\bcommit\w*",
        r"\btest\b",
        r"\b(?:is|are|as|when|once) (?:it is |they are |each is )?written\b",
    )


def case_lanes_card_review():
    lane_cases("skills/autometta-card-review/SKILL.md")


def case_lanes_run_design():
    lane_cases("skills/autometta-run-design/SKILL.md")


def case_depends_on_for_checks():
    design = read("skills/autometta-run-design/SKILL.md")
    gates = section(design, "## 3. ")
    require("Gates" in gates.splitlines()[0], "run-design section 3 is no longer the gates section")
    one_block_with(
        gates, "Checks that run an earlier card's contract",
        r"checks",
        r"contract",
        r"depends on",
        r"earlier",
        r"\bbatch\b",
        r"red/green after|qualified",
    )


def case_no_real_reference():
    for rel in ("skills/yolo/SKILL.md", "skills/autometta-card-review/SKILL.md", "skills/autometta-run-design/SKILL.md"):
        text = read(rel).lower()
        for token in ("op://", "/users/", "op-refs.local", "service-account"):
            require(token not in text, f"{rel} contains {token}")


cases = dict(
    fix_loop_amendment=case_fix_loop_amendment,
    restored_trees=case_restored_trees,
    auth_one_element_per_reference=case_auth_one_element_per_reference,
    auth_every_invocation_quoted=case_auth_every_invocation_quoted,
    seat_limits_not_defects=case_seat_limits_not_defects,
    lanes_card_review=case_lanes_card_review,
    lanes_run_design=case_lanes_run_design,
    depends_on_for_checks=case_depends_on_for_checks,
    no_real_reference=case_no_real_reference,
)
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except (AssertionError, OSError, subprocess.SubprocessError) as err:
        sys.exit(f"FAIL: {CARD}: {name}: {err}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 337-skill-wording-truth-ups\n'
