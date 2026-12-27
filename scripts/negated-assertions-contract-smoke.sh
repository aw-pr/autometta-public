#!/usr/bin/env bash
# negated-assertions-contract-smoke.sh [gate|dashboard|stall]: an assertion
# that errexit ignores is refused, and the corrected ones can fail.
# With no argument every group runs. The stall group reads the process table.
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$scratch/config" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME" "$AUTOMETTA_HOME" "$XDG_CONFIG_HOME"
fail() { printf 'FAIL: 355: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/355-negated-assertions-can-fail.md
group="${1:-all}"
case "$group" in all|gate|dashboard|stall) ;; *) fail "unknown group $group" ;; esac

gate_group() {
  python3 -I - "$root" "$scratch" <<'PY'
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
gate = root / "scripts/check-contract-test-gate.sh"
tag = "AUTOMETTA-CONTRACT"
head = f"#!/usr/bin/env bash\n# {tag}-NONE reason=fixture\nset -euo pipefail\n"
smoke = "scripts/example-smoke.sh"
count = 0


def fail(case, evidence):
    print(f"FAIL: 355: {case}: {evidence}", file=sys.stderr)
    raise SystemExit(1)


def git(*args):
    subprocess.run(["git", *args], check=True, capture_output=True)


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


def write(files):
    for name, text in files.items():
        Path(name).parent.mkdir(parents=True, exist_ok=True)
        Path(name).write_text(text)


def run(*args, env=None):
    return subprocess.run(["bash", str(gate), *args], capture_output=True, text=True, env=env)


kinds = ("negated command", "bare [[ ]] test")
NEGATED, BARE = kinds


def findings(result):
    return [s for s in result.stderr.splitlines() if any(k in s for k in kinds)]


def expect(case, result, lines, path=smoke, kind=NEGATED, others=0):
    """Refused at exactly these lines of this kind, or accepted when there are none."""
    found = findings(result)
    ok = len(found) == len(lines) and all(
        f.startswith(f"contract-gate: {path}:{n}: ") and kind in f for f, n in zip(found, lines))
    total = len(lines) + others
    if total and f"contract-gate: {total} contract-test freeze violation(s)" not in result.stderr:
        ok = False
    if not ok or result.returncode != (1 if total else 0):
        fail(case, f"wanted {kind} at {lines} of {total}, got exit {result.returncode}: {result.stderr.strip()!r}")


def offer(case, body, lines, kind=NEGATED):
    """The body, from line 4 of a new smoke."""
    fresh({})
    write({smoke: head + body})
    git("add", "-A")
    expect(case, run(), lines, kind=kind)


# Each dead place, for each kind of assertion, alone in a new smoke.
for kind, dead in ((NEGATED, "! test -e /"), (BARE, "[[ -e /nowhere ]]")):
    name = kind.split()[0]
    for case, body, line in [
        ("top-level", f"{dead}\necho done\n", 4),
        ("loop-body", f"for i in 1; do\n  {dead}\ndone\necho done\n", 5),
        ("condition-body", f"if true; then\n  {dead}\nfi\necho done\n", 5),
        ("mid-function", f"f() {{\n  {dead}\n  echo done\n}}\nf\n", 5),
        ("under-a-disable", f"# shellcheck disable=SC2251\n{dead}\necho done\n", 5),
    ]:
        offer(f"{name}-dead-{case}", body, [line], kind)
    for case, body in [
        ("handler", f"{dead} || exit 1\necho done\n"),
        ("continued-handler", f"{dead} \\\n  || exit 1\necho done\n"),
        ("condition", f"if {dead}; then exit 1; fi\necho done\n"),
        ("condition-over-lines", f"if test -e /nowhere ||\n   {dead}; then exit 1; fi\necho done\n"),
        ("function-status", f"f() {{\n  {dead}\n}}\nf\necho done\n"),
        ("one-line-function", f"f() {{ {dead}; }}\nf\necho done\n"),
        ("last-command", f"echo done\n{dead}\n"),
        ("heredoc", f"cat >/dev/null <<'X'\n{dead}\nX\necho done\n"),
        ("quoted", f"printf '%s' '\n{dead}\n' >/dev/null\necho done\n"),
        ("comment", f"# {dead}\necho done\n"),
    ]:
        offer(f"{name}-live-{case}", body, [])
offer("negated-dead-pipeline", "! echo a | grep -q a\necho done\n", [4])
offer("bare-dead-two-tests", "[[ -e / ]] && [[ -e /nowhere ]]\necho done\n", [4], BARE)
offer("bare-dead-with-a-comment", "[[ -e /nowhere ]]  # why\necho done\n", [4], BARE)
offer("bare-dead-with-a-semicolon", "[[ -e /nowhere ]];\necho done\n", [4], BARE)
offer("bare-live-guard", "[[ -e /nowhere ]] && echo found\necho done\n", [])

# A ShellCheck configuration, in the repository or the home, changes nothing.
dead, bare = "! test -e /nowhere\n", "[[ -e /nowhere ]]\n"
silence = "disable=SC2251\n"
probe = subprocess.run(["shellcheck", "--shell=bash", "--include=SC2251", "-"],
                       input=head + dead + "echo done\n", capture_output=True, text=True)
if probe.returncode != 1:
    fail("setup", f"shellcheck does not report the control line: exit {probe.returncode}")
for case, rc in (("configuration-in-repository", Path(".shellcheckrc")),
                 ("configuration-in-home", Path(os.environ["HOME"]) / ".shellcheckrc")):
    fresh({})
    write({smoke: head + dead + "echo done\n"})
    git("add", "-A")
    rc.write_text(silence)
    muted = subprocess.run(["shellcheck", "--shell=bash", "--include=SC2251", "-"],
                           input=head + dead + "echo done\n", capture_output=True, text=True)
    if muted.returncode:
        fail("setup", f"{case} does not silence a plain shellcheck")
    result = run()
    rc.unlink()
    expect(case, result, [4])

# The other two modes see the same line, and each mode reads its own content.
fresh({})
write({smoke: head + dead + "echo done\n"})
expect("mode-worktree", run("--worktree"), [4])
clean = head + "echo done\n"
fresh({})
write({smoke: clean})
git("add", "-A")
write({smoke: head + dead + "echo done\n"})
expect("staged-clean-worktree-dead", run(), [])
expect("worktree-dead-staged-clean", run("--worktree"), [4])
git("add", "-A")
write({smoke: clean})
expect("staged-dead-worktree-clean", run(), [4])
expect("worktree-clean-staged-dead", run("--worktree"), [])


def sha(text):
    return "sha256:" + hashlib.sha256(text.encode()).hexdigest()


def frozen_files(block, digest=None):
    """A card and its oracle, whose block starts at line 4."""
    return {card: f"# Card\n\n## Contract test\n\n- **Test file:** `{oracle}`\n- **Assertions digest:** `{digest or sha(block)}`\n",
            oracle: f"#!/usr/bin/env bash\nset -e\n# {tag}-BEGIN card={card}\n{block}\n# {tag}-END\n"}


card, oracle = "stage-cards/90-example.md", "scripts/oracle-smoke.sh"
fresh(frozen_files("echo frozen"))
base = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
expect("mode-verify-card-clean", run("--verify-card", card, "--base", base), [])
write({smoke: head + dead + "echo done\n"})
git("add", "-A")
git("commit", "-qm", "candidate")
expect("mode-verify-card", run("--verify-card", card, "--base", base), [4])

# Inside a frozen block, with the digest recorded; and beside a stale digest,
# where both violations are named.
for name, line, kind in (("negated", dead, NEGATED), ("bare", bare, BARE)):
    fresh({})
    write(frozen_files(line + "echo frozen"))
    git("add", "-A")
    expect(f"{name}-in-a-frozen-block", run(), [4], oracle, kind)
fresh(frozen_files("echo frozen"))
write({oracle: frozen_files(dead + "echo changed")[oracle]})
git("add", "-A")
result = run()
expect("beside-a-stale-digest", result, [4], oracle, others=1)
if f"{oracle}: frozen assertions changed but their card {card} is not in this commit" not in result.stderr:
    fail("beside-a-stale-digest", result.stderr)

# A line that is already dead on the base does not stop work on the same smoke,
# moved, renamed or untouched. A new one beside it is the only one named.
for name, line, other, kind in (("negated", dead, "! test -e /elsewhere\n", NEGATED),
                                ("bare", "\t" + bare, "[[ -e /elsewhere ]]\n", BARE)):
    legacy = head + line + "echo done\n"
    fresh({smoke: legacy})
    write({smoke: legacy.replace(line, "echo first\n" + line)})
    git("add", "-A")
    expect(f"{name}-legacy-moved", run(), [])
    write({smoke: head + line + other + "echo done\n"})
    git("add", "-A")
    expect(f"{name}-legacy-beside-new", run(), [5], kind=kind)
    write({smoke: head + line + "  " + line.strip() + "\necho done\n"})
    git("add", "-A")
    expect(f"{name}-legacy-beside-other-indentation", run(), [5], kind=kind)
    renamed = "scripts/renamed-smoke.sh"
    fresh({smoke: legacy + "echo filler\n" * 20})
    git("mv", smoke, renamed)
    write({renamed: legacy + "echo filler\n" * 20 + "echo more\n"})
    git("add", "-A")
    expect(f"{name}-legacy-renamed", run(), [], renamed)
    # The same text could fail on the base, as the end of a function.
    live = f"f() {{\n{line}}}\nf\n"
    fresh({smoke: head + live})
    write({smoke: head + live.replace("}\n", "echo more\n}\n")})
    git("add", "-A")
    expect(f"{name}-was-live-on-the-base", run(), [5], kind=kind)
legacy = head + dead + "echo done\n"

# print keeps its bytes, and a test that is not a shell script is not judged.
write(frozen_files(dead + bare + "echo frozen"))
result = run("print", oracle)
if (result.returncode, result.stdout, result.stderr) != (0, sha(dead + bare + "echo frozen") + "\n", ""):
    fail("print-unchanged", (result.returncode, result.stdout, result.stderr))
other = "tests/example_test.py"
not_shell = {name.replace(oracle, other): text.replace(oracle, other)
             for name, text in frozen_files("echo frozen").items()}
not_shell[other] = not_shell[other].replace("set -e\n", "set -e\n" + dead + bare)
fresh({})
write(not_shell)
git("add", "-A")
expect("not-shell", run(), [], other)

# Without a working ShellCheck the verdict is as before, with one note.
tools = scratch / "tools"
tools.mkdir()
for name in ("git", "python3", "bash"):
    (tools / name).symlink_to(shutil.which(name))
env = {**os.environ, "PATH": f"{tools}:/usr/bin:/bin"}
if shutil.which("shellcheck", path=env["PATH"]):
    fail("setup", "shellcheck is on the reduced PATH")


def notes(result):
    return [s for s in result.stderr.splitlines() if "shellcheck" in s.lower()]


for case in ("shellcheck-absent", "shellcheck-broken"):
    if case.endswith("broken"):
        (tools / "shellcheck").write_text("#!/bin/sh\nexit 2\n")
        (tools / "shellcheck").chmod(0o755)
    fresh({})
    write({smoke: legacy, renamed: head + bare + "echo done\n"})
    git("add", "-A")
    result = run(env=env)
    expect(case, result, [])
    if len(notes(result)) != 1 or not notes(result)[0].startswith("contract-gate: "):
        fail(case, f"wanted one note naming shellcheck, got {result.stderr!r}")
    # The note shows what was offered to ShellCheck: no shell candidate, and an
    # unchanged named oracle, are not.
    fresh({})
    write(not_shell)
    git("add", "-A")
    result = run(env=env)
    expect(f"{case}-no-shell-candidate", result, [])
    if notes(result):
        fail(f"{case}-no-shell-candidate", result.stderr)
    fresh(frozen_files(dead + bare + "echo frozen"))
    base = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    result = run("--verify-card", card, "--base", base, env=env)
    expect(f"{case}-unchanged-oracle", result, [])
    if notes(result):
        fail(f"{case}-unchanged-oracle", result.stderr)
fresh({})
write({smoke: legacy})
write({renamed: "#!/usr/bin/env bash\necho done\n"})
git("add", "-A")
if run(env=env).returncode != 1:
    fail("shellcheck-broken", "an unmarked smoke is no longer refused")

# Every smoke in this repository, offered as new, beside two planted lines. The
# negated class is empty today, and every bare finding is a line of its own.
# Each copy opts out of its card, so a dead line is all the gate can refuse.
planted = "scripts/zz-planted-smoke.sh"
fresh({})
Path("scripts").mkdir()
smokes = sorted((root / "scripts").glob("*-smoke.sh"))
if len(smokes) < 100:
    fail("setup", f"only {len(smokes)} smokes found")
for path in smokes:
    Path("scripts", path.name).write_text(
        path.read_text().replace(tag, "FIXTURE") + f"# {tag}-NONE reason=fixture\n")
write({planted: head + dead + bare + "echo done\n"})
git("add", "-A")
result = run()
found = [s for s in findings(result) if NEGATED in s]
total = f"contract-gate: {len(findings(result))} contract-test freeze violation(s)"
if result.returncode != 1 or total not in result.stderr or len(found) != 1 or not found[0].startswith(f"contract-gate: {planted}:4: "):
    fail("repository-sweep", (result.returncode, found))
touched = set()
for line in (s for s in findings(result) if BARE in s):
    path, number = line.removeprefix("contract-gate: ").split(":")[:2]
    text = Path(path).read_text().splitlines()[int(number) - 1].strip()
    if not (text.startswith("[[ ") and " ]]" in text):
        fail("repository-sweep", (line, text))
    touched.add(path)
if planted not in touched:
    fail("repository-sweep", "the planted bare test was not named")

# The same lines, once on the base, stop no later edit to those smokes.
git("commit", "-qm", "adopted")
for path in touched:
    with open(path, "a") as handle:
        handle.write("# touched\n")
git("add", "-A")
result = run()
if result.returncode != 0 or findings(result):
    fail("repository-adopted", f"exit {result.returncode}: {result.stderr.strip()!r}")
print("PASS 355 gate")
PY
}

# A copy of the scripts, so a planted failure never touches the checkout.
copy_scripts() {
  rm -rf "$scratch/copy"
  mkdir "$scratch/copy"
  cp -R "$root/scripts" "$root/schemas" "$root/templates" "$scratch/copy/"
}

# run_copy <smoke> <expected failure line, or empty for a pass> <case>
run_copy() {
  local rc=0 want="$2" case_name="$3"
  bash "$scratch/copy/scripts/$1" >"$scratch/out" 2>&1 </dev/null || rc=$?
  if [[ -z "$want" ]]; then
    [[ $rc -eq 0 ]] || fail "$case_name: the unchanged smoke exits $rc: $(tail -1 "$scratch/out")"
    return 0
  fi
  [[ $rc -ne 0 ]] || fail "$case_name: the smoke passes with the failure planted"
  grep -Fxq "$want" "$scratch/out" || fail "$case_name: not failed by its own assertion: $(tail -1 "$scratch/out")"
}

dashboard_group() {
  local text
  copy_scripts
  run_copy dashboard-fail-closed-smoke.sh "" dashboard-control
  for text in '0 cards' '$0.00 actual'; do
    copy_scripts
    cat >>"$scratch/copy/scripts/lib/tui/render.py" <<PY


_true_render = render


class _Planted:
    def __init__(self, frame):
        self.frame = frame

    def text(self):
        return self.frame.text() + "\n$(printf '%s' "$text")"


def render(*args, **kwargs):
    return _Planted(_true_render(*args, **kwargs))
PY
    run_copy dashboard-fail-closed-smoke.sh "FAIL: 103: the TUI shows $text" "dashboard-shows-$text"
  done
  printf 'PASS 355 dashboard\n'
}

stall_group() {
  local mutant pid
  pgrep -P $$ >/dev/null 2>&1 || [[ $? -eq 1 ]] || fail "stall: this seat cannot read the process table"
  copy_scripts
  run_copy stall-kill-smoke.sh "" stall-control
  # Nothing is signalled, the child alone is orphaned, or a process carrying
  # the marker is left behind.
  for mutant in wrapper child marker; do
    copy_scripts
    case "$mutant" in
      wrapper) printf '\nterminate_process_tree() { :; }\n' ;;
      child) printf '\nterminate_process_tree() { kill -TERM "$1"; sleep 0.5; }\n' ;;
      marker)
        printf '\neval "true_$(declare -f terminate_process_tree)"\n'
        printf 'terminate_process_tree() { true_terminate_process_tree "$1"; bash -c '\''sleep 20; :'\'' "$marker" >/dev/null 2>&1 & echo "$!" >"%s"; sleep 0.5; }\n' "$scratch/left.pid"
        ;;
    esac >>"$scratch/copy/scripts/tick.sh"
    case "$mutant" in
      wrapper) run_copy stall-kill-smoke.sh 'FAIL: 109: the wrapper is still alive' "stall-$mutant" ;;
      child) run_copy stall-kill-smoke.sh 'FAIL: 109: the child is still alive' "stall-$mutant" ;;
      marker)
        run_copy stall-kill-smoke.sh 'FAIL: 109: a process still carries the marker' "stall-$mutant"
        pid="$(cat "$scratch/left.pid")"
        pkill -TERM -P "$pid" 2>/dev/null || true
        kill -TERM "$pid" 2>/dev/null || true
        ;;
    esac
  done
  printf 'PASS 355 stall\n'
}

if [[ "$group" == all || "$group" == dashboard ]]; then dashboard_group; fi
if [[ "$group" == all || "$group" == stall ]]; then stall_group; fi
if [[ "$group" == all || "$group" == gate ]]; then gate_group; fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 355 negated assertions can fail (%s)\n' "$group"
