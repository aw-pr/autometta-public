#!/usr/bin/env bash
# Frozen contract test for stage card 454: the contract gate refuses an
# assertion in a case arm that errexit ignores, and accepts one that can fail.
# Offline. Needs ShellCheck. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$scratch/config" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$XDG_CONFIG_HOME"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/454-case-arm-assertions-can-fail.md
python3 -I - "$root" "$scratch" "${@:-all}" <<'PY'
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
gate = root / "scripts/check-contract-test-gate.sh"
tag = "AUTOMETTA-" + "CONTRACT"
head = f"#!/usr/bin/env bash\n# {tag}-NONE reason=fixture\nset -euo pipefail\n"
smoke = "scripts/example-smoke.sh"
NEGATED, BARE = "negated command", "bare [[ ]] test"
KINDS = ((NEGATED, "! test -e /"), (BARE, "[[ -e /nowhere ]]"))
count = 0


def fail(case, evidence):
    sys.exit(f"FAIL: 454-case-arm-assertions-can-fail: {case}: {evidence}")


def git(*args):
    subprocess.run(["git", *args], check=True, capture_output=True)


def write(files):
    for name, text in files.items():
        Path(name).parent.mkdir(parents=True, exist_ok=True)
        Path(name).write_text(text)


def fresh(files):
    """A new repository whose one commit holds files."""
    global count
    count += 1
    repo = scratch / f"repo-{count}"
    repo.mkdir()
    os.chdir(repo)
    git("init", "-q")
    git("config", "user.name", "fixture")
    git("config", "user.email", "fixture@local")
    write({"README": "fixture\n", **files})
    git("add", "-A")
    git("commit", "-qm", "base")


def run(*args, env=None):
    return subprocess.run(["bash", str(gate), *args], capture_output=True, text=True, env=env)


def expect(case, result, wanted, path=smoke):
    """Refused at exactly these (line, kind) pairs, in order, or accepted when there are none."""
    found = [s for s in result.stderr.splitlines() if NEGATED in s or BARE in s]
    ok = len(found) == len(wanted) and all(
        s.startswith(f"contract-gate: {path}:{n}: ") and kind in s for s, (n, kind) in zip(found, wanted))
    if wanted and f"contract-gate: {len(wanted)} contract-test freeze violation(s)" not in result.stderr:
        ok = False
    if not ok or result.returncode != (1 if wanted else 0):
        fail(case, f"wanted {wanted}, got exit {result.returncode}: {result.stderr.strip()!r}")


def offer(case, body, wanted):
    """The body, from line 4 of a new smoke."""
    syntax = subprocess.run(["bash", "-n"], input=body, capture_output=True, text=True)
    if syntax.returncode:
        fail("setup", f"{case} is not shell: {syntax.stderr.strip()}")
    fresh({})
    write({smoke: head + body})
    git("add", "-A")
    expect(case, run(), wanted)


def refused():
    """Each dead place in an arm, for each kind, alone in a new smoke."""
    for kind, dead in KINDS:
        for case, body, line in [
            ("on-the-pattern-line", f"case a in\n  a) {dead} ;;\n  *) echo b ;;\nesac\necho done\n", 5),
            ("ends-its-arm", f"case a in\n  a)\n    echo b\n    {dead}\n    ;;\nesac\necho done\n", 7),
            ("terminator-on-its-line", f"case a in\n  a)\n    echo b\n    {dead} ;;\nesac\necho done\n", 7),
            ("starts-its-arm", f"case a in\n  a) {dead}\n    echo b ;;\nesac\necho done\n", 5),
            ("inside-its-arm", f"case a in\n  a)\n    echo b\n    {dead}\n    echo c ;;\nesac\necho done\n", 7),
            ("last-arm-unterminated", f"case a in\n  b) echo b ;;\n  *) {dead}\nesac\necho done\n", 6),
            ("alternatives", f"case a in\n  a|b) {dead} ;;\nesac\necho done\n", 5),
            ("parenthesised-pattern", f"case a in\n  (a) {dead} ;;\nesac\necho done\n", 5),
            ("quoted-pattern", f"case a in\n  \"a b\"|*.sh) {dead} ;;\nesac\necho done\n", 5),
            ("trailing-comment", f"case a in\n  a) {dead} ;; # why\nesac\necho done\n", 5),
            ("under-a-disable", f"case a in\n  # shellcheck disable=SC2251\n  a) {dead} ;;\nesac\necho done\n", 6),
            ("under-a-disable-on-the-case", f"# shellcheck disable=SC2251\ncase a in\n  a) {dead} ;;\nesac\necho done\n", 6),
            ("in-a-function-that-goes-on", f"f() {{\n  case a in\n    a) {dead} ;;\n  esac\n  echo b\n}}\nf\n", 6),
            ("inside-the-arm-of-a-last-case", f"f() {{\n  case a in\n    a) {dead}\n      echo b ;;\n  esac\n}}\nf\n", 6),
            ("inside-its-arm-with-a-handler-after-esac", f"case a in\n  a) {dead}\n    echo b ;;\nesac || exit 1\necho done\n", 5),
            ("inside-the-arm-of-a-case-as-a-condition", f"if case a in\n  a) {dead}\n    echo b ;;\nesac; then echo c; fi\necho done\n", 5),
            ("in-a-loop", f"for i in 1 2; do\n  case $i in\n    1) {dead} ;;\n  esac\n  echo b\ndone\n", 6),
            ("nested", f"case a in\n  a)\n    case b in\n      b) {dead} ;;\n    esac ;;\nesac\necho done\n", 7),
            ("after-a-nested-case", f"case a in\n  a)\n    case b in\n      b) echo b ;;\n    esac\n    {dead} ;;\nesac\necho done\n", 9),
        ]:
            offer(f"refused: {kind}: {case}", body, [(line, kind)])
    offer("refused: negated pipeline", "case a in\n  a) ! echo a | grep -q a ;;\nesac\necho done\n", [(5, NEGATED)])
    offer("refused: two bare tests", "case a in\n  a) [[ -e / ]] && [[ -e /nowhere ]] ;;\nesac\necho done\n", [(5, BARE)])


def accepted():
    """Each place where a failure is seen, and text that is no command."""
    for kind, dead in KINDS:
        for case, body in [
            ("handler", f"case a in\n  a) {dead} || exit 1 ;;\nesac\necho done\n"),
            ("handler-on-the-next-line", f"case a in\n  a) {dead} ||\n    exit 1 ;;\nesac\necho done\n"),
            ("handler-after-esac", f"case a in\n  a) {dead} ;;\n  *) false ;;\nesac || exit 1\necho done\n"),
            ("condition-in-an-arm", f"case a in\n  a) if {dead}; then exit 1; fi ;;\nesac\necho done\n"),
            ("case-as-a-condition", f"if case a in\n  a) {dead} ;;\nesac; then exit 1; fi\necho done\n"),
            ("function-status", f"f() {{\n  case \"$1\" in\n    a) {dead} ;;\n    *) return 1 ;;\n  esac\n}}\nf a\necho done\n"),
            ("function-status-own-line", f"f() {{\n  case \"$1\" in\n    a)\n      echo b\n      {dead}\n      ;;\n  esac\n}}\nf a\necho done\n"),
            ("nested-function-status", f"f() {{\n  case a in\n    a)\n      case b in\n        b) {dead} ;;\n      esac\n      ;;\n  esac\n}}\nf\necho done\n"),
            ("last-command", f"echo done\ncase a in\n  a) {dead} ;;\nesac\n"),
            ("heredoc", f"cat >/dev/null <<'X'\ncase a in\n  a) {dead} ;;\nesac\nX\necho done\n"),
            ("quoted", f"printf '%s' '\ncase a in\n  a) {dead} ;;\nesac\n' >/dev/null\necho done\n"),
            ("comment", f"case a in\n  # a) {dead} ;;\n  a) echo b ;;\nesac\necho done\n"),
        ]:
            offer(f"accepted: {kind}: {case}", body, [])
    offer("accepted: guard", "case a in\n  a) [[ -e /nowhere ]] && echo found ;;\nesac\necho done\n", [])


def not_judged():
    """The four forms the card leaves alone, though errexit ignores the test in each."""
    for kind, dead in KINDS:
        for case, body in [
            ("a command over two lines", f"case a in\n  a) {'! echo a |' if kind == NEGATED else '[[ -e /nowhere &&'}\n    {'grep -q a' if kind == NEGATED else '-e / ]]'} ;;\nesac\necho done\n"),
            ("a case on one line", f"case a in a) {dead} ;; esac\necho done\n"),
            ("a command before it on the line", f"case a in\n  a) echo b; {dead} ;;\nesac\necho done\n"),
            ("a command after it on the line", f"case a in\n  a) {dead}; echo b ;;\nesac\necho done\n"),
            ("the end of an arm in a command substitution", f"x=$(case a in\n  (a) {dead} ;;\nesac)\necho done\n"),
            ("inside an arm in a command substitution", f"x=$(case a in\n  (a) {dead}\n    echo b ;;\nesac)\necho done\n"),
        ]:
            offer(f"not_judged: {kind}: {case}", body, [])


def seven():
    """The arms that cards 436 and 437 repaired, as they were, are refused."""
    offer("seven: card 229's settings arm", r'''detail=x
  case "$kind" in
    unclassified) grep -Fq 'Unclassified criteria: 7, 9.' "$case_dir/episode.before" ;;
    mixed) grep -Fq 'Unclassified criteria: 5.' "$case_dir/episode.before" ;;
    settings) [[ "$detail" == *'invalid Loop allowance'* ]] ;;
  esac
  fire
''', [(8, BARE)])
    offer("seven: the landing smoke's arms", r'''case "$fault" in
  tracked|unrelated|chmod)
    [[ "$(git -C "$work" ls-files --stage)" == "$before" ]]
    [[ "$(git -C "$work" rev-parse HEAD)" == "$candidate" && "$(git -C "$repo" rev-parse HEAD)" == "$base" ]]
    [[ "$(yq -r '.stages[0].status' "$yaml")" == stalled ]]
    case "$fault" in
      chmod) [[ "$(reassessment_file_mode "$work/memory/facts.jsonl")" == 700 ]] ;;
      unrelated) [[ "$(cat "$work/operator")" == operator ]] ;;
    esac
    [[ "$(wc -l < "$repo/state/cost-log.jsonl" | tr -d ' ')" == 1 ]]
    ;;
esac
echo done
''', [(n, BARE) for n in (6, 7, 8, 10, 11, 13)])


def legacy():
    """A line dead on the base stops nobody. A new one beside it, or one that could fail before, is named."""
    for kind, dead in KINDS:
        other = dead.replace("/", "/other", 1)
        arms = f"case a in\n  a) {dead} ;;\n"
        old = head + arms + "esac\necho done\n" + "echo filler\n" * 20
        fresh({smoke: old})
        write({smoke: old.replace("case a in\n", "echo first\ncase a in\n")})
        git("add", "-A")
        expect(f"legacy: {kind}: moved", run(), [])
        write({smoke: old.replace("esac\n", f"  b) {other} ;;\nesac\n")})
        git("add", "-A")
        expect(f"legacy: {kind}: beside a new one", run(), [(6, kind)])
        git("reset", "-q", "--hard")
        renamed = "scripts/renamed-smoke.sh"
        git("mv", smoke, renamed)
        write({renamed: old + "echo more\n"})
        git("add", "-A")
        expect(f"legacy: {kind}: renamed", run(), [], renamed)
        live = f"f() {{\n{arms}esac\n}}\nf\n"
        fresh({smoke: head + live})
        write({smoke: head + live.replace("esac\n", "esac\necho more\n")})
        git("add", "-A")
        expect(f"legacy: {kind}: could fail on the base", run(), [(6, kind)])


def modes():
    """The working tree, the named card and a frozen block are judged alike, and one note covers no ShellCheck."""
    dead = "case a in\n  a) [[ -e /nowhere ]] ;;\nesac\necho done"
    fresh({})
    write({smoke: head + dead + "\n"})
    expect("modes: --worktree", run("--worktree"), [(5, BARE)])
    card, oracle = "stage-cards/90-example.md", "scripts/oracle-smoke.sh"

    def frozen(block):
        digest = "sha256:" + hashlib.sha256(block.encode()).hexdigest()
        return {card: f"# Card\n\n## Contract test\n\n- **Test file:** `{oracle}`\n- **Assertions digest:** `{digest}`\n",
                oracle: f"#!/usr/bin/env bash\nset -e\n# {tag}-BEGIN card={card}\n{block}\n# {tag}-END\n"}

    fresh(frozen("echo frozen"))
    base = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    write({smoke: head + dead + "\n"})
    expect("modes: --verify-card", run("--verify-card", card, "--base", base), [(5, BARE)])
    fresh({})
    write(frozen(dead))
    git("add", "-A")
    expect("modes: in a frozen block", run(), [(5, BARE)], oracle)
    git("commit", "-qm", "frozen")
    base = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    expect("modes: an unchanged oracle", run("--verify-card", card, "--base", base), [])

    tools = scratch / "tools"
    tools.mkdir()
    for name in ("git", "python3", "bash"):
        (tools / name).symlink_to(shutil.which(name))
    env = {**os.environ, "PATH": f"{tools}:/usr/bin:/bin"}
    if shutil.which("shellcheck", path=env["PATH"]):
        fail("setup", "shellcheck is on the reduced PATH")
    fresh({})
    write({smoke: head + dead + "\n"})
    git("add", "-A")
    result = run(env=env)
    expect("modes: no ShellCheck", result, [])
    if sum("shellcheck" in s.lower() for s in result.stderr.splitlines()) != 1:
        fail("modes: no ShellCheck", f"wanted one note, got {result.stderr!r}")


def on_an_arm(text, number):
    """Whether the test on this line stands directly in a case arm: only there may `;; x) :` take its place."""
    lines = text.split("\n")
    line = lines[number - 1]
    for start in [i for i in range(len(line)) if line.startswith(("[[ ", "! "), i)]:
        def parses(instead):
            changed = "\n".join(lines[:number - 1] + [line[:start] + instead] + lines[number:])
            return subprocess.run(["bash", "-n"], input=changed, capture_output=True, text=True).returncode == 0
        end = " ;;" if ";;" in line[start:] else ""
        if parses(";; (x) :" + end) and not parses(";; ;;" + end):
            return True
    return False


def tree():
    """Every smoke in this repository, offered as new, has no refused assertion in an arm. Two planted ones are named."""
    fresh({})
    smokes = sorted((root / "scripts").glob("*-smoke.sh"))
    if len(smokes) < 100:
        fail("setup", f"only {len(smokes)} smokes found")
    write({f"scripts/{path.name}": path.read_text().replace(tag, "FIXTURE") + f"# {tag}-NONE reason=fixture\n" for path in smokes})
    planted = "scripts/zz-planted-smoke.sh"
    write({planted: head + "[[ -e /nowhere ]]\ncase a in\n  a) [[ -e /nowhere ]] ;;\n  b)\n    ! test -e /\n    ;;\nesac\necho done\n"})
    git("add", "-A")
    result = run()
    arms, places = [], []
    for line in (s for s in result.stderr.splitlines() if NEGATED in s or BARE in s):
        path, number = line.removeprefix("contract-gate: ").split(":")[:2]
        places.append(f"{path}:{number}")
        if on_an_arm(Path(path).read_text(), int(number)):
            arms.append(f"{path}:{number}")
    if f"{planted}:4" not in places:
        fail("tree", f"the planted plain test was not named: {places}")
    if arms != [f"{planted}:6", f"{planted}:8"]:
        fail("tree", f"wanted the two planted arms alone, got {arms}")


cases = {entry.__name__: entry for entry in (refused, accepted, not_judged, seven, legacy, modes, tree)}
chosen = list(cases) if sys.argv[3:] == ["all"] else sys.argv[3:]
if not shutil.which("shellcheck"):
    fail("setup", "this seat has no ShellCheck")
for name in chosen:
    if name not in cases:
        fail("setup", f"no such case: {name}")
    cases[name]()
print(f"PASS: 454-case-arm-assertions-can-fail ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
