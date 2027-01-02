#!/usr/bin/env bash
# Frozen contract test for stage card 496: an assertion that reads a command's
# output gives the same answer however busy the host is, and card 279 pins only
# its declaration line. Offline: no agent starts. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/496-smokes-hold-under-load.md
python3 -I - "$root" "$scratch" "${@:-all}" <<'PY'
from collections import Counter
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
ours = root / "stage-cards/496-smokes-hold-under-load.md"
MARK = "# AUTOMETTA-" + "CONTRACT-"  # in halves, or the gate counts a second block here
FILES = [f"scripts/{name}-smoke.sh" for name in (
    "card-lint", "fleet-watch", "lesson-receipts", "proposals", "repo-ticker",
    "state-branch", "ticker-spend", "verifier-route-matrix")] + ["tests/contract-gate-smoke.sh"]
QUIET = re.compile(r"(?<!\|)\|&?(?!\|)[^|;&]*?\b[efz]?grep\b[^|;&]*?\s(?:-[A-Za-z]*q[A-Za-z]*|--quiet|--silent)(?=\s|$)")
# A quiet grep and, among its operands or before it, a process substitution.
CALL = r"\b[efz]?grep\b(?:'[^']*'|\"(?:[^\"\\]|\\.)*\"|[^|;&'\"])*?\s(?:-[A-Za-z]*q[A-Za-z]*|--quiet|--silent)(?=\s)"
FED = re.compile(CALL + r"(?:'[^']*'|\"(?:[^\"\\]|\\.)*\"|[^|;&'\"<]|<(?!\())*<\(" + r"|<\([^)]*\)\s*(?:\w+=\S*\s+|command\s+)*" + CALL)


def fail(case, evidence):
    sys.exit(f"FAIL: 496-smokes-hold-under-load: {case}: {evidence}")


def piped_lines(text, form=QUIET):
    """Each logical line, outside another card's frozen block, that feeds a quiet grep by FORM."""
    found, held, logical = [], False, ""
    rows = text.split("\n")
    for number, row in enumerate(rows):
        if row.startswith(MARK + "BEGIN") and "/157-" not in row:
            held = True
        if not row.lstrip().startswith("#") or logical:
            logical += " " + row.strip().rstrip("\\")
            follows = rows[number + 1].lstrip() if number + 1 < len(rows) else ""
            if row.endswith("\\") or re.search(r"\|&?\s*$", row) or re.match(r"\|[^|]", follows):
                continue
            if not held and form.search(logical):
                found.append(logical.strip())
        logical = ""
        if row.startswith(MARK + "END"):
            held = False
    return found


def piped():
    """No loose line in the nine files, nor card 157's block, pipes into a quiet grep, however it is written."""
    caught = ["printf '%s\\n' \"$out\" | grep -q x", "echo \"$out\" | grep -Eq 'x'", "cmd \\\n  | grep -q x", "cmd |\n  grep -q x",
              "cmd\\\n | LC_ALL=C grep -Fq x", "cmd |& grep --quiet x", "cmd | grep -E -q x", "cmd | { grep -q x; }",
              "cmd | command grep -qx x", "a | sed s/a/b/ | egrep -q x"]
    clean = ["grep -q x <<<\"$out\"", "grep -q x \"$file\"", "[[ -s f ]] || grep -q x f", "cmd | grep -c x", "# cmd | grep -q x",
             "cmd | sort; grep -q x f"]
    for text in caught:
        if not piped_lines(text):
            fail("piped", f"the scan misses {text!r}")
    for text in clean:
        if piped_lines(text):
            fail("piped", f"the scan wrongly reports {text!r}")
    fed = ["grep -q x < <(cmd)", "grep -Eq 'a|b' < <(cmd arg)", "grep -q \"x\" <(cmd)", "grep -q x \\\n  < <(cmd | sort)", "< <(cmd) grep -q x",
           "if ! LC_ALL=C grep --quiet x < <(cmd); then"]
    for text in fed:
        if not piped_lines(text, FED):
            fail("piped", f"the scan misses {text!r}")
    for text in [*clean, "grep -q x <<<\"$(cmd)\"", "grep -q '<(' f", "sort < <(cmd); grep -q x f", "grep -c x < <(cmd)"]:
        if piped_lines(text, FED):
            fail("piped", f"the scan wrongly reports {text!r}")
    left = [f"{name}: {row}" for name in FILES for row in piped_lines((root / name).read_text())]
    if left:
        fail("piped", f"{len(left)} lines still pipe into a quiet grep, first {left[0][:160]}")
    left = [f"{name}: {row}" for name in FILES for row in piped_lines((root / name).read_text(), FED)]
    if left:
        fail("piped", f"a quiet grep reads a process substitution, whose exit status is lost: {left[0][:160]}")


def kept():
    """Against HEAD: every quiet grep keeps its options and its pattern, and none is lost. For this card's candidate only."""
    call = re.compile(r"""grep(?: -[A-Za-z]+)* -[A-Za-z]*q[A-Za-z]*(?: -[A-Za-z]+)* (?:"(?:[^"\\]|\\.)*"|\$?'[^']*'|[^\s;)|]+)""")
    for name in FILES:
        head = subprocess.run(["git", "-C", str(root), "show", f"HEAD:{name}"], capture_output=True, text=True, check=True).stdout
        before, now = (Counter(call.findall(text)) for text in (head, (root / name).read_text()))
        if not before:
            fail("kept", f"{name}: no quiet grep read at HEAD")
        if before != now:
            fail("kept", f"{name}: lost {list(before - now)}, gained {list(now - before)}")


def run_smoke(smoke, target, body):
    """One smoke in a copy of the tree where TARGET is a wrapper. BODY sees its output in $out and its exit in $rc."""
    tree = scratch / "tree"
    shutil.rmtree(tree, ignore_errors=True)
    tree.mkdir()
    for name in ("scripts", "schemas", "templates"):
        shutil.copytree(root / name, tree / name, symlinks=True)
    shutil.copy(root / "op-refs.sh", tree)
    path = tree / target
    real = path.with_name(path.stem + "-real.sh")
    path.rename(real)
    path.write_text(f"""#!/usr/bin/env bash
mark="{scratch}/once"
seen="{scratch}/seen"
rc=0
out="$("$(dirname "${{BASH_SOURCE[0]}}")/{real.name}" "$@")" || rc=$?
flood() {{ head -c 300000 /dev/zero | tr '\\0' "$1" || exit 141; }}
{body}
[[ -z "$out" ]] || printf '%s\\n' "$out"
[[ -z "$out" || -z "${{fill:-}}" ]] || {{ printf 'flooded\\n' >>"$seen"; flood "$fill"; }}
exit "$rc"
""")
    path.chmod(0o755)
    for name in ("once", "seen"):
        (scratch / name).unlink(missing_ok=True)
    done = subprocess.run(["bash", str(tree / smoke)], capture_output=True, text=True, stdin=subprocess.DEVNULL,
                          env={"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "TMPDIR": str(scratch)})
    said = [line for line in (done.stdout + done.stderr).splitlines() if re.search("pass|fail", line, re.I)]
    seen = (scratch / "seen").read_text().split() if (scratch / "seen").exists() else []
    return done.returncode, (said or ["no PASS or FAIL line"])[-1][:200], seen


PROPOSALS = ("scripts/proposals-smoke.sh", "scripts/proposals.sh")
WATCH = ("scripts/fleet-watch-smoke.sh", "scripts/fleet-watch.sh")
LINT = ("scripts/card-lint-smoke.sh", "scripts/card-lint.sh")


def flooded():
    """300,000 more bytes after the matching line: more than a pipe holds, so the old form fails every time."""
    for smoke, target, body in ((*PROPOSALS, r"fill='\n'"), (*WATCH, r"fill='\n'"), (*LINT, '[[ "$*" == *--json* ]] || fill=.')):
        status, said, seen = run_smoke(smoke, target, body)
        if "flooded" not in seen:
            fail("flooded", f"{smoke}: the longer output was never read")
        if status:
            fail("flooded", f"{smoke}: exit {status}: {said}")


def bites():
    """What must be absent is seen when present, at the head of a long output as well."""
    ledger = '"$PROPOSALS_LEDGER_PATH"'
    for smoke, target, body, words in (
            (*PROPOSALS, f"""[[ "$*" == unlifted ]] && grep -q '"repo": *"lab"' {ledger} && {{ out="20-thing"; fill='\\n'; }}""",
             "a proposal citing the artefact should clear the line"),
            (*PROPOSALS, f"""gone="$(jq -r 'select(.event == "dismissed").id' {ledger} 2>/dev/null)"
[[ "$*" == list && -n "$gone" ]] && {{ out="$gone"; fill='\\n'; }}""", "a dismissal should not be open"),
            (*LINT, """[[ "$*" == *42-high.md ]] && { out="NOTE planted"; fill=.; }""",
             "a card with no frontier pin carries a note")):
        status, said, _ = run_smoke(smoke, target, body)
        if status == 0 or words not in said:
            fail("bites", f"planted text did not raise {words!r}: exit {status}: {said}")


def status():
    """A command that prints the right words and then exits 1 still fails the assertion that reads it."""
    once = """[[ -e "$mark" ]] || {{ {when} && {{ : >"$mark"; rc=1; }}; }}"""
    for smoke, target, when in (
            (*PROPOSALS, '[[ "$*" == lint && "$out" == PASS* ]]'),
            (*WATCH, """[[ "$*" != *--json* && "$out" == *'HALT failure-cap'* ]]"""),
            (*PROPOSALS, """[[ "$*" == unlifted ]] && grep -q '"repo": *"lab"' "$PROPOSALS_LEDGER_PATH" """)):
        code, said, _ = run_smoke(smoke, target, once.format(when=when))
        if not (scratch / "once").exists():
            fail("status", f"{smoke}: the failing call was never made")
        if code == 0:
            fail("status", f"{smoke}: passes though the command it read exited 1 when {when}")
    # These two assertions stand inside "$(...)", where Bash 3.2 drops errexit. They read git itself.
    smoke, shim, git = "scripts/state-branch-smoke.sh", scratch / "bin", shutil.which("git")
    shim.mkdir()
    for call in ("ls-tree -r --name-only autometta/state", "log -1 --format=%b autometta/state"):
        (scratch / "once").unlink(missing_ok=True)
        (shim / "git").write_text(f"""#!/usr/bin/env bash
[[ "$*" == *" {call}" && ! -e "{scratch}/once" ]] || exec "{git}" "$@"
: >"{scratch}/once"
"{git}" "$@"
exit 1
""")
        (shim / "git").chmod(0o755)
        done = subprocess.run(["/bin/bash", str(root / smoke)], capture_output=True, text=True, stdin=subprocess.DEVNULL,
                              env={"PATH": f"{shim}:{os.environ['PATH']}", "HOME": os.environ["HOME"], "TMPDIR": str(scratch)})
        if not (scratch / "once").exists():
            fail("status", f"{smoke}: the failing call was never made: git {call}")
        if done.returncode == 0:
            fail("status", f"{smoke}: passes though git {call} exited 1")


def declaration():
    """Card 279's test holds the declaration line, and leaves the rest of the usage smoke alone."""
    tree = scratch / "declared"
    (tree / "scripts").mkdir(parents=True)
    test, usage = (f"scripts/{name}-smoke.sh" for name in ("usage-smoke-declaration-contract", "claude-usage-segments"))
    shutil.copy(root / test, tree / test)
    first, line, *rest = (root / usage).read_text().splitlines(keepends=True)
    for label, rows, wanted in (
            ("as it stands", [first, line, *rest], 0),
            ("a case added below", [first, line, *rest, "echo another case\n"], 0),
            ("an existing line edited", [first, line, "# edited\n", *rest[1:]], 0),
            ("no declaration", [first, *rest], 1),
            ("the declaration third", [first, "#\n", line, *rest], 1),
            ("another reason", [first, line.replace("standalone", "separate"), *rest], 1),
            ("a longer reason", [first, line.rstrip("\n") + " today\n", *rest], 1)):
        (tree / usage).write_text("".join(rows))
        done = subprocess.run(["bash", str(tree / test)], capture_output=True, text=True)
        said = (done.stdout + done.stderr).strip()
        if done.returncode != wanted or (wanted and "missing regression declaration" not in said):
            fail("declaration", f"{label}: exit {done.returncode}, wanted {wanted}: {said[:160]}")


OWNERS = (
    ("stage-cards/157-a-card-is-linted-before-it-is-queued.md", "scripts/card-lint-smoke.sh", "b6d3cfde3cab2fed1bf4df98674e6fa43821a75a16589882f05cb9c955b52ef1", "4f639e123d59338f0bd6f3d80c40a05c89a210521a6a51c7478e9ed236fce527", "e0fbcd8dfcd121d845c06ebca8aeaa53bb1d33d3d2dcfd0c0476a17c5692f363"),
    ("stage-cards/279-usage-smoke-declaration.md", "scripts/usage-smoke-declaration-contract-smoke.sh", "bcc57400be57f6c88a6ab6663d0757b20f3252790531e36e629d7478fc4c4ab5", "5c2a148bd6c8873519ebc57039231cabb91a55833bcf082a05d11e9d2b6756a0", "8532be8087eaf96f558606afd4c03d4a1c76a89eaa89206fec11c1b976e18c93"))


def owners():
    """Cards 157 and 279 carry the listed digests, say why and on whose word, and keep their history."""
    approval = re.search(r'(?m)^- \*\*Approval:\*\* .*?"([^"\n]{2,})"', ours.read_text())
    if not approval:
        fail("owners", "card 496 quotes no approval from the operator")
    for name, smoke, before, after, history in OWNERS:
        done = subprocess.run(["bash", str(root / "scripts/check-contract-test-gate.sh"), "print", str(root / smoke)],
                              capture_output=True, text=True)
        if done.stdout.strip() != f"sha256:{after}":
            fail("owners", f"{smoke} is not amended as card 496 lists: {done.stdout.strip() or done.stderr.strip()}")
        text = (root / name).read_text()
        lines = re.findall(r"(?m)^- \*\*Assertions digest:\*\*.*$", text)
        if len(lines) != 1 or f"sha256:{after}" not in lines[0]:
            fail("owners", f"{name} does not declare the new digest")
        body, heading, note = text.partition("\n## Amendment, ")
        if not heading or not re.match(r"\d{1,2} [A-Z][a-z]+ \d{4}\n", note) or re.search(r"(?m)^#", note):
            fail("owners", f"{name} does not end with one dated Amendment section")
        if hashlib.sha256(body.replace(after, before).rstrip("\n").encode()).hexdigest() != history:
            fail("owners", f"{name} changed outside its digest line and the new Amendment")
        for want in ("ard 496", approval[1], smoke, before, after):
            if want not in note:
                fail("owners", f"the Amendment on {name} does not name {want}")


cases = {entry.__name__: entry for entry in (piped, flooded, bites, status, declaration, owners, kept)}
# kept compares with HEAD, so it judges this card's candidate and is run by name.
chosen = [name for name in cases if name != "kept"] if sys.argv[3:] == ["all"] else sys.argv[3:]
for name in chosen:
    if name not in cases:
        fail("setup", f"no such case: {name}")
    cases[name]()
print(f"PASS: 496-smokes-hold-under-load ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
