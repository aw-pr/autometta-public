#!/usr/bin/env bash
# Usage: preparation-tiers-contract-smoke.sh [case]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/377-preparation-trial-ends.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
python3 -I - "$root" "$scratch" "${1:-}" <<'PY'
import re
import shutil
import subprocess
import sys
from pathlib import Path

root, scratch, only = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
CARD = "377-preparation-trial-ends"
REVIEW = "skills/autometta-card-review/SKILL.md"
ORACLE = "skills/autometta-oracle/SKILL.md"
DESIGN = "skills/autometta-run-design/SKILL.md"
OWNER = "stage-cards/247-preparation-trial.md"
OWNER_SMOKE = "scripts/preparation-trial-contract-smoke.sh"
OLD_DIGEST = "sha256:e0ecb53bdb683f727c2328a6b6ae9db3b62b2482a15ffff5d5fccb9d73661841"
TIERS = r"^Preparation by card tier$"
STEPS = ("cold read", "regression rehearsal", "claims closure")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def read(rel, base=root):
    return (base / rel).read_text(encoding="utf-8")


def bounds(text, heading):
    """Character span of the body under the first heading matching the pattern."""
    start = level = None
    offset = 0
    for line in text.splitlines(keepends=True):
        match = re.match(r"(#{2,3}) (.*)", line.rstrip("\n"))
        if level is None:
            if match and re.search(heading, match[2], re.I):
                start, level = offset + len(line), len(match[1])
        elif match and len(match[1]) <= level:
            return start, offset
        offset += len(line)
    require(level is not None, f"missing section {heading}")
    return start, offset


def section(text, heading):
    start, end = bounds(text, heading)
    return text[start:end]


def norm(text):
    return " ".join(re.sub(r"[*`]", "", text).lower().split())


def split_blocks(text):
    return [b for b in re.split(r"\n(?=\s*(?:[-*]|\d+\.)\s)|\n\s*\n", text) if b.strip()]


def sentences(text):
    return [s for b in split_blocks(text) for s in re.split(r"(?<=[.;:])\s+(?=[a-z])", norm(b))]


def step8(text):
    match = re.search(r"^8\. \*\*Lint and queue.*?(?=^\S)", text[1:], re.M | re.S)
    require(match, "oracle skill lost step 8")
    return match[0]


def case_trial_removed():
    for tree in ("skills", "templates"):
        for path in sorted((root / tree).rglob("*.md")):
            rel = path.relative_to(root)
            flat = norm(path.read_text(encoding="utf-8"))
            require(not re.search(r"preparation[- ]trial", flat), f"{rel} still names the preparation trial")
            require(not re.search(r"\btrial (?:start|runs|ends)|(?:during|while|over) the trial", flat),
                    f"{rel} still carries trial terms")
    body = norm(section(read(REVIEW), TIERS))
    for stale in (r"roll(?:ed)? ?back", r"\b20 ?(?:%|per ?cent)", r"\b65 ?(?:%|per ?cent)", r"14 days|two weeks",
                  r"20\d\d-\d\d-\d\d", r"no new card-time check"):
        require(not re.search(stale, body), f"the tier section still carries {stale}")


def case_tiers_and_steps():
    body = section(read(REVIEW), TIERS)
    for tier, terms in (("harness card", ("scripts/", "skills/", "schemas/", "templates/", "autometta repo")),
                        ("ui card", ("pixel", "browser", "native window", "live terminal")),
                        ("ordinary card", ("everything else",))):
        require(any(norm(b).lstrip("- ").startswith(tier) and all(t in norm(b) for t in terms) for b in split_blocks(body)),
                f"the {tier} definition is missing or lost one of {terms}")
    lines = sentences(body)
    for step in STEPS:
        require(any(step in s and "optional" in s and "ordinary" in s for s in lines),
                f"no sentence makes the {step} optional on ordinary cards")
        require(not any(step in s and "optional" in s and re.search(r"harness|\bui\b", s)
                        and not re.search(r"required|every|all|full", s) for s in lines),
                f"the {step} is optional on harness or UI cards")
    require(any("harness" in s and re.search(r"\bui\b", s) and re.search(r"requir|full|every|all\b", s)
                and not re.search(r"\bnot\b|\bno longer\b", s) for s in lines),
            "no sentence keeps the steps required on harness and UI cards")
    require(any("precedence" in norm(b) or "override" in norm(b) for b in split_blocks(body)),
            "the ordinary-card exceptions no longer take precedence over the numbered steps")
    for term, what in ((r"every card", "every-card gates"), (r"strict lint|card-lint\S* --strict", "strict lint"),
                       (r"card-test", "card-test"), (r"base[- ]red", "base-red proof"),
                       (r"negative-case|cross-check", "the negative-case cross-check"),
                       (r"fresh chat", "the fresh batch chat"), (r"receipt", "the preparation receipt")):
        require(re.search(term, norm(body)), f"the tier section lost {what}")


def case_pointers():
    step = norm(step8(read(ORACLE)))
    require("cold read by default" in step, "oracle step 8 no longer makes the cold read the default")
    require(any("cold read" in s and "optional" in s and "ordinary" in s for s in re.split(r"(?<=\.)\s", step)),
            "oracle step 8 does not make the cold read optional on an ordinary card")
    spend = section(read(DESIGN), r"^5\. Spend plan")
    require(any(re.search(r"\btier\b", norm(b)) and "ordinary" in norm(b) and "autometta-card-review" in norm(b)
                for b in re.split(r"\n\s*\n", spend)), "run-design section 5 does not size preparation by card tier")
    headings = {re.sub(r"[^a-z0-9 -]", "", h.lower()).replace(" ", "-")
                for h in re.findall(r"^#{2,3} (.*)$", read(REVIEW), re.M)}
    for rel in (ORACLE, DESIGN):
        for anchor in re.findall(r"autometta-card-review/SKILL\.md#([\w-]+)", read(rel)):
            require(anchor in headings, f"{rel} links to a missing card-review heading: {anchor}")


def owner_smoke(tree):
    return subprocess.run(["bash", str(tree / OWNER_SMOKE)], text=True, capture_output=True, timeout=120)


def case_owner_amended():
    printed = subprocess.run(["bash", str(root / "scripts/check-contract-test-gate.sh"), "print", OWNER_SMOKE],
                             cwd=root, text=True, capture_output=True, timeout=30)
    digest = printed.stdout.strip()
    require(printed.returncode == 0 and digest != OLD_DIGEST, "card 247's smoke still carries its trial expectations")
    card = read(OWNER)
    recorded = re.findall(r"^- \*\*Assertions digest:\*\* `(sha256:[0-9a-f]{64})`$", card, re.M)
    require(recorded == [digest], f"card 247 records {recorded}, its smoke is {digest}")
    note = re.search(r"^## Amendment\b.*?(?=^## |\Z)", card, re.M | re.S)
    require(note and all(t in note[0] for t in ("377", "P-20261222-4fbb", OLD_DIGEST, digest)),
            "card 247 has no Amendment section naming card 377, P-20261222-4fbb and both digests")
    result = owner_smoke(root)
    require(result.returncode == 0, "the amended smoke fails here: " + (result.stderr or result.stdout).strip()[-200:])


def in_section(rel, heading, change):
    def apply(tree):
        text = read(rel, tree)
        start, end = bounds(text, heading)
        body = change(text[start:end])
        require(body != text[start:end], "a tooth changed nothing in " + rel)
        (tree / rel).write_text(text[:start] + body + text[end:], encoding="utf-8")
    return apply


def without(pattern):
    return lambda body: re.sub(pattern, "omitted", body, flags=re.I)


def oracle_tooth(tree):
    text = read(ORACLE, tree)
    step = step8(text)
    (tree / ORACLE).write_text(text.replace(step, re.sub("ordinary", "any", step, flags=re.I)), encoding="utf-8")


def case_owner_keeps_its_teeth():
    """The amended smoke must still fail when the settled rule is damaged."""
    teeth = {f"{step} no longer optional": in_section(REVIEW, TIERS, lambda body, step=step: re.sub(
        r"\s+".join(step.split()), "omitted", body, flags=re.I)) for step in STEPS}
    teeth.update({
        "harness definition dropped": in_section(REVIEW, TIERS, without(r"harness\s+card")),
        "UI definition dropped": in_section(REVIEW, TIERS, without(r"UI\s+card")),
        "ordinary definition dropped": in_section(REVIEW, TIERS, without(r"ordinary\s+card")),
        "every-card gates dropped": in_section(REVIEW, TIERS, without(r"card-test")),
        "receipt dropped": in_section(REVIEW, TIERS, without(r"receipt")),
        "fresh chat dropped": in_section(REVIEW, TIERS, without(r"fresh")),
        "trial start restored": in_section(REVIEW, TIERS, lambda b: b + "- **Trial start:** 2026-12-08\n\n"),
        "rollback restored": in_section(REVIEW, TIERS, lambda b: b + "Roll back if card or oracle defects exceed 20 per cent of stages.\n\n"),
        "oracle step 8 loses its ordinary-card rule": oracle_tooth,
        "run-design stops sizing by tier": in_section(DESIGN, r"^5\. Spend plan", without(r"ordinary")),
    })
    for number, (label, damage) in enumerate(teeth.items()):
        tree = scratch / f"tooth-{number}"
        (tree / "scripts").mkdir(parents=True)
        shutil.copytree(root / "skills", tree / "skills")
        shutil.copy(root / OWNER_SMOKE, tree / OWNER_SMOKE)
        if number == 0:
            require(owner_smoke(tree).returncode == 0, "the undamaged copy already fails card 247's smoke")
        damage(tree)
        require(owner_smoke(tree).returncode != 0, f"card 247's amended smoke passes with: {label}")


cases = {name[5:]: value for name, value in list(globals().items()) if name.startswith("case_")}
if only and only not in cases:
    sys.exit("unknown case: " + only)
for name, run_case in cases.items():
    if only and only != name:
        continue
    try:
        run_case()
    except AssertionError as error:
        sys.exit(f"FAIL: {CARD}: {name}: {error}")
    print("PASS", name)
PY
# AUTOMETTA-CONTRACT-END

printf 'PASS: 377-preparation-trial-ends\n'
