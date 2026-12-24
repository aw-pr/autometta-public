#!/usr/bin/env bash
# Frozen contract test for stage card 452: the effort-flag, state-writable and
# local-route smokes judge the whole of what a dispatch passed, however large the
# prompt and however slow the stub. Offline. Run one case with: $0 <case>.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/452-three-smokes-read-the-whole-capture.md
python3 -I - "$root" "$@" <<'PY'
import os, shutil, subprocess, sys, tempfile
from pathlib import Path

root = Path(sys.argv[1])
case = ""
EFFORT, STATE, LOCAL = "effort-flags-smoke.sh", "state-writable-smoke.sh", "local-route-smoke.sh"
SMOKES = (EFFORT, STATE, LOCAL)
CHMOD = 'chmod +x "$stub_dir/op-fetch"\n'

def require(ok, reason):
    if not ok:
        sys.exit(f"FAIL: 452-three-smokes-read-the-whole-capture: {case}: {reason}")

class Tree:
    """A copy of the checkout with its own home, run with none of the caller's state."""
    def __enter__(self):
        # A dispatch left in the background may still be writing when the tree goes.
        self.tmp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.top = Path(self.tmp.name).resolve()
        self.path = self.top / "tree"
        self.path.mkdir()
        for name in ("scripts", "templates", "schemas", "docs"):
            shutil.copytree(root / name, self.path / name, symlinks=True)
        shutil.copy(root / "op-refs.sh", self.path)
        home = self.top / "home"
        home.mkdir()
        self.env = {"PATH": os.environ["PATH"], "HOME": str(home), "TMPDIR": str(self.top),
                    "AUTOMETTA_HOME": str(home), "PHAT_CONTROLLER_HOME": str(home)}
        return self

    def __exit__(self, *_):
        self.tmp.cleanup()

    def long_prompts(self):
        """A prompt larger than any pipe: a reader that stops at its match always cuts off the writer."""
        for name in ("worker-prompt.md", "verifier-prompt.md"):
            with (self.path / "templates" / name).open("a") as prompt:
                prompt.write("\nThis line only makes the prompt long.\n" * 8000)

    def wrap(self, smoke, body):
        """Put a wrapper in front of the smoke's own op-fetch stub, which it then runs."""
        path = self.path / "scripts" / smoke
        text = (root / "scripts" / smoke).read_text()
        require(text.count(CHMOD) == 1, f"{smoke} holds {text.count(CHMOD)} of the line: {CHMOD.strip()}")
        wrapper = self.top / f"wrapper-{smoke}"
        wrapper.write_text("#!/usr/bin/env bash\n" + body)
        path.write_text(text.replace(CHMOD, CHMOD +
            'mv "$stub_dir/op-fetch" "$stub_dir/op-fetch.real"\n'
            f'cp "{wrapper}" "$stub_dir/op-fetch"\n' + CHMOD))

    def run(self, smoke):
        done = subprocess.run(["bash", str(self.path / "scripts" / smoke)], cwd=self.path, env=self.env,
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=900)
        said = [line.strip() for line in (done.stdout + done.stderr).splitlines() if "FAIL: " in line]
        return done.returncode, said

    def passes(self, smoke, when):
        code, said = self.run(smoke)
        require(code == 0, f"{smoke} exits {code} {when}: {(said or ['no FAIL line'])[0]}")

def pipe():
    """A captured prompt larger than any pipe does not turn a match into a miss."""
    with Tree() as tree:
        tree.long_prompts()
        for smoke in SMOKES:
            tree.passes(smoke, "with a prompt larger than a pipe")

def half():
    """The stub waits a tenth of a second before each line it writes, so a reader can arrive half way."""
    with Tree() as tree:
        shim, witness = tree.top / "slow-printf", tree.top / "witness"
        shim.write_text(f'printf() {{ sleep 0.1; : >>"{witness}"; builtin printf "$@"; }}\n')
        for smoke in SMOKES:
            witness.unlink(missing_ok=True)
            tree.wrap(smoke, f'export BASH_ENV="{shim}"\nexec "$0.real" "$@"\n')
            tree.passes(smoke, "with a slow capture")
            require(witness.exists(), f"the stub in {smoke} does not write its capture with printf, so this case proves nothing")

def late():
    """The dispatch is backgrounded, and on a busy host its stub starts seconds later."""
    with Tree() as tree:
        for smoke in SMOKES:
            tree.wrap(smoke, 'sleep 4\nexec "$0.real" "$@"\n')
            tree.passes(smoke, "when the stub starts four seconds late")

# smoke, arguments no dispatch may carry, the assertions that have to refuse them
FORBIDDEN = (
    (EFFORT, "--effort", ["claude worker with no effort field still dispatches"]),
    (STATE, "--add-dir", ["claude worker passes no --add-dir"]),
    (LOCAL, "--model --oss --dangerously-bypass-approvals-and-sandbox",
     ["local worker argv carries no --model flag", "subscription-mode worker still uses --model, not --oss",
      "no route drops the sandbox to silence the prompt"]),
)

def refuses(tree, smoke, assertions, when):
    code, said = tree.run(smoke)
    require(code != 0, f"{smoke} exits 0 {when}")
    for assertion in assertions:
        require(any(assertion in line for line in said), f"{smoke} {when}: no FAIL at: {assertion}")

def forbidden(long):
    with Tree() as tree:
        if long:
            tree.long_prompts()
        for smoke, arguments, assertions in FORBIDDEN:
            tree.wrap(smoke, f'exec "$0.real" {arguments} "$@"\n')
            if smoke == LOCAL and not long:
                # The sandbox assertion reads without waiting at the base, so what it sees there
                # depends on timing. The long-prompt case holds it.
                assertions = assertions[:-1]
            refuses(tree, smoke, assertions, f"although every dispatch carries {arguments}")

def hidden():
    """A forbidden argument is still seen when the prompt behind it is larger than a pipe."""
    forbidden(True)

def bites():
    """Control: with the ordinary prompt the forbidden arguments are refused."""
    forbidden(False)

# smoke, the assertions that something is absent, which an empty capture must not satisfy
ABSENT = (
    (EFFORT, ["claude CLI verifier with no effort field still dispatches unchanged",
              "SDK verifier with no effort field still dispatches unchanged",
              "panel-opus with no effort field dispatches unchanged",
              "panel-codex with no effort field dispatches unchanged"]),
    (STATE, ["claude worker passes no --add-dir"]),
    (LOCAL, ["local worker argv carries no --model flag", "no route drops the sandbox to silence the prompt"]),
)

def silent():
    """A dispatch from which nothing was captured satisfies no assertion of absence."""
    with Tree() as tree:
        nothing = ('export AUTOMETTA_SMOKE_CAPTURE="$TMPDIR/thrown-away"\n'
                   '[[ -z "${AUTOMETTA_SMOKE_CAPTURE_DIR:-}" ]] || export AUTOMETTA_SMOKE_CAPTURE_DIR="$TMPDIR"\n'
                   'exec "$0.real" "$@"\n')
        for smoke, assertions in ABSENT:
            tree.wrap(smoke, nothing)
            refuses(tree, smoke, assertions, "when nothing is captured")

cases = [pipe, half, late, hidden, bites, silent]
chosen = sys.argv[2:] or [entry.__name__ for entry in cases]
for case in chosen:
    match = [entry for entry in cases if entry.__name__ == case]
    require(match, "no such case")
    match[0]()
print(f"PASS: 452-three-smokes-read-the-whole-capture ({' '.join(chosen)})")
PY
# AUTOMETTA-CONTRACT-END
