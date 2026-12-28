#!/usr/bin/env bash
# Frozen contract for stage card 492. Worktree readiness warns when the
# subscriber's TypeScript config can follow the state link into archived
# sources. Offline, on temporary repositories.
#
# Usage: archived-typescript-warning-contract-smoke.sh [case...]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/492-archived-typescript-warning.md
python3 -IB - "$root" "$@" <<'PY'
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root, wanted = Path(sys.argv[1]), sys.argv[2:]
NAME = "492-archived-typescript-warning"
CARD = "stage-cards/90-example.md"
BASES = {"base.json": '{"include": ["src"]}', "exbase.json": '{"exclude": ["state"]}',
         "filesbase.json": '{"files": ["src/a.ts"]}',
         "config/sub.json": '{"include": ["../src"], "exclude": ["../state"]}',
         "config/open.json": '{"include": ["../**/*.ts"]}'}

# Each verdict is what `tsc --listFilesOnly` of TypeScript 5.9.3 did with a
# state directory that is a symlink, as it is in a run worktree.
FOLLOWS = {
    "no include": "{}",
    "promo-flow": '{"include": ["next-env.d.ts", "**/*.ts", "**/*.tsx", ".next/types/**/*.ts", "**/*.mts"],'
                  ' "exclude": ["node_modules", "docs/**"]}',
    "tsx only": '{"include": ["**/*.tsx"]}',
    "mts only": '{"include": ["**/*.mts"]}',
    "the root itself": '{"include": ["."]}',
    "leading dot": '{"include": ["./**/*"]}',
    "state by name": '{"include": ["src", "state"]}',
    "one directory, then any": '{"include": ["*/**/*.ts"]}',
    "question mark": '{"include": ["st?te/**/*.ts"]}',
    "files and include": '{"files": ["src/a.ts"], "include": ["**/*.ts"]}',
    "one stage excluded": '{"exclude": ["state/uat/10-old"]}',
    "others excluded": '{"exclude": ["dist", "docs/**"]}',
    "tests excluded": '{"exclude": ["**/*.test.ts"]}',
    "only ts excluded": '{"exclude": ["**/*.ts"]}',
    "named tests only": '{"include": ["src", "**/*.spec.ts"]}',
    "comments and trailing commas": '// c\n{ /* x */ "include": ["**/*.ts",], // y\n'
                                    ' "exclude": ["node_modules", /* "state" */ ],\n}',
    "exclude overrides the base": '{"extends": "./exbase.json", "exclude": ["dist"]}',
    "include from a base in a directory": '{"extends": "./config/open.json"}',
    "base from a package": '{"extends": "@x/none/tsconfig.json"}',
}
STAYS_OUT = {
    "src": '{"include": ["src", "scripts"]}',
    "top level only": '{"include": ["*.ts", "src/**/*.ts"]}',
    "one star": '{"include": ["*"]}',
    "one level": '{"include": ["*/*.ts"]}',
    "other extension": '{"include": ["**/*.mjs"]}',
    "files": '{"files": ["src/a.ts"]}',
    "tests named and excluded": '{"include": ["src", "**/*.spec.ts"], "exclude": ["**/*.spec.ts"]}',
    "state": '{"exclude": ["node_modules", "state"]}',
    "state slash": '{"exclude": ["state/"]}',
    "dot state": '{"exclude": ["./state"]}',
    "state any": '{"exclude": ["state/**"]}',
    "state any file": '{"exclude": ["state/**/*"]}',
    "state uat": '{"exclude": ["state/uat"]}',
    "any state": '{"exclude": ["**/state"]}',
    "any state any": '{"exclude": ["**/state/**"]}',
    "star": '{"exclude": ["st*"]}',
    "output directory": '{"compilerOptions": {"outDir": "state"}}',
    "include from the base": '{"extends": "./base.json"}',
    "base without its suffix": '{"extends": "./base"}',
    "exclude from the base": '{"extends": "./exbase.json"}',
    "several bases": '{"extends": ["./base.json", "./exbase.json"]}',
    "base in a directory": '{"extends": "./config/sub.json"}',
    "files from the base": '{"extends": "./filesbase.json"}',
}


class Failed(Exception):
    pass


def expect(ok, reason):
    if not ok:
        raise Failed(reason)


def readiness(config, code=0):
    """The lines that readiness prints with this tsconfig.json."""
    path = Path("repo/tsconfig.json")
    if config is None:
        path.unlink(missing_ok=True)
    else:
        path.write_text(config)
    proc = subprocess.run([root / "scripts/worktree-readiness.sh", "repo", "repo/" + CARD], text=True, capture_output=True,
                          timeout=30)
    expect(proc.returncode == code, f"exit {proc.returncode}, not {code}, with {config!r}: {proc.stderr}")
    expect(proc.stdout == "", f"stdout holds {proc.stdout!r}")
    return proc.stderr.splitlines()


def warns(label, lines):
    expect(len(lines) == 1, f"{label}: wanted one warning, got {lines}")
    for term in ("tsconfig.json", "state/uat", "exclude"):
        expect(term in lines[0], f"{label}: the warning does not say {term!r}: {lines[0]}")


def case_follows():
    """A config that reaches the archive earns one warning, and readiness still exits 0."""
    for label, config in FOLLOWS.items():
        warns(label, readiness(config))


def case_stays_out():
    """A config that does not reach it earns nothing. The control shows that the check ran."""
    warns("control", readiness("{}"))
    for label, config in STAYS_OUT.items():
        lines = readiness(config)
        expect(not lines, f"{label}: {lines}")


def case_deliberate():
    """A file of the archive listed under files is a choice, not an accident."""
    listed = '"files": ["state/uat/10-old/verifier/arch.ts"]'
    lines = readiness("{" + listed + "}")
    expect(not lines, f"a listed file is warned about: {lines}")
    warns("beside an include that reaches the rest", readiness("{" + listed + ', "include": ["**/*.ts"]}'))


def case_quiet():
    """No tsconfig.json at the root means no output, whatever TypeScript lies elsewhere."""
    expect(not readiness(None), "a repository without tsconfig.json is warned")
    Path("repo/web").mkdir()
    Path("repo/web/tsconfig.json").write_text("{}")
    expect(not readiness(None), "a nested tsconfig.json, which cannot reach state by default, is warned about")


def case_before_evidence():
    """The warning is about what the config can reach, so an empty archive earns it too."""
    Path("repo/state/uat/10-old/verifier/arch.ts").unlink()
    warns("an empty archive", readiness("{}"))


def case_unreadable():
    """A config that cannot be read is named as unchecked, in one line, and blocks nothing."""
    for label, config in (("not JSON", '{"include": ['), ("not an object", "[]"), ("wrong shape", '{"include": "src"}'),
                          ("missing base", '{"extends": "./gone.json"}'), ("a cycle", '{"extends": "./tsconfig.json"}')):
        lines = readiness(config)
        expect(len(lines) == 1 and "tsconfig.json" in lines[0] and "could not" in lines[0], f"{label}: {lines}")


def case_dependencies():
    """The exits and messages about node_modules and bad metadata stay as they are."""
    card = Path("repo", CARD)
    text = card.read_text()
    card.write_text(text + "- **Worktree dependencies:** local-copy\n")
    lines = readiness("{}", code=1)
    expect(sum("Restore a readable node_modules" in line for line in lines) == 1, f"the node_modules message went: {lines}")
    warns("beside a missing node_modules", [line for line in lines if "node_modules" not in line])
    card.write_text(text + "- **Worktree dependencies:** link\n")
    lines = readiness("{}", code=2)
    expect(any("Invalid Worktree dependencies" in line for line in lines), f"the metadata message went: {lines}")


def case_queue():
    """Queueing shows the warning, queues the card and leaves the evidence and the config alone."""
    Path("repo/tsconfig.json").write_text("{}")

    def tree():
        files = [Path("repo/tsconfig.json"), *(p for p in Path("repo/state/uat").rglob("*") if p.is_file())]
        return {str(p): (p.lstat().st_mtime_ns, hashlib.sha256(p.read_bytes()).hexdigest()) for p in files}

    before = tree()
    expect(len(before) == 2, f"control: the snapshot holds {sorted(before)}")
    Path("repo/state/state.yaml").write_text('{"stages":[]}\n')
    proc = subprocess.run([root / "scripts/add-stage.sh", "repo", "repo/" + CARD], text=True, capture_output=True)
    expect(proc.returncode == 0, f"add-stage exits {proc.returncode}: {proc.stderr[-300:]}")
    expect("90-example" in Path("repo/state/state.yaml").read_text(), "the card was not queued")
    warns("add-stage", [line for line in proc.stderr.splitlines() if "tsconfig.json" in line])
    expect(tree() == before, "queueing changed the evidence or the config")


def case_docs():
    """The setup guide says what the warning means."""
    text = (root / "docs/setup.md").read_text().split("\n### Worktree dependencies\n", 1)[1].split("\n## ", 1)[0]
    for term in ("tsconfig.json", "state/uat", "exclude"):
        expect(term in text, f"docs/setup.md: Worktree dependencies does not say {term!r}")


cases = {name[5:]: run for name, run in list(globals().items()) if name.startswith("case_")}
unknown = [name for name in wanted if name not in cases]
if unknown:
    sys.exit(f"FAIL: {NAME}: unknown case {unknown[0]}; choose from {' '.join(cases)}")
failed = False
for key in [key for key in os.environ if key.startswith(("GIT_", "AUTOMETTA_", "PHAT_CONTROLLER_"))]:
    del os.environ[key]
for name in wanted or cases:
    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.path.realpath(tmp)
        os.chdir(tmp)
        os.environ.update(HOME=tmp, AUTOMETTA_HOME=tmp + "/controller", PHAT_CONTROLLER_HOME=tmp + "/controller",
                          GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", AUTOMETTA_WAKEUPS="0")
        for file, text in {**BASES, ".gitignore": "state/\n", "src/a.ts": "export const a = 1;\n",
                           "state/uat/10-old/verifier/arch.ts": "import 'gone';\n",
                           CARD: "# Stage card 90: fixture\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n"
                                 "- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n- **Dispatch:** serial\n"}.items():
            path = Path("repo", file)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        for argv in (["init", "-q", "-b", "dev"], ["add", "-A"],
                     ["-c", "user.name=Fixture", "-c", "user.email=fixture@local", "commit", "-qm", "base"]):
            subprocess.run(["git", "-C", "repo", *argv], check=True, capture_output=True)
        try:
            cases[name]()
        except Failed as reason:
            print(f"FAIL: {NAME}: {name}: {reason}", file=sys.stderr)
            failed = True
        else:
            print("PASS", name)
        os.chdir("/")
sys.exit(int(failed))
PY
# AUTOMETTA-CONTRACT-END
printf 'PASS: 492-archived-typescript-warning\n'
