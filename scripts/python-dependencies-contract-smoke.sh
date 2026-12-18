#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { printf 'FAIL: 307: %s\n' "$*" >&2; exit 1; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/python-deps.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/307-python-dependencies.md
case "${1:-imports}" in
  declarations)
    req=scripts/requirements-core.txt
    [[ -s "$req" ]] || fail "missing core requirements"
    names="$(sed -E 's/#.*//; s/^[[:space:]]*//; /^$/d; s/[[:space:]]*[<>=!~].*$//; s/[[:space:]]*$//' "$req" | LC_ALL=C sort)"
    [[ "$names" == $'PyYAML\njsonschema' ]] || fail "expected only PyYAML and jsonschema"
    python3 -B - "$req" <<'PY' || fail "invalid declaration or incompatible SDK pin"
import sys
from pathlib import Path

try:
    from packaging.requirements import Requirement
except ImportError:
    from pip._vendor.packaging.requirements import Requirement

for line in Path(sys.argv[1]).read_text().splitlines():
    spec = line.partition("#")[0].strip()
    if spec:
        req = Requirement(spec)
        if req.marker or req.extras or req.url:
            sys.exit(1)
        if req.name == "jsonschema" and "4.23.0" not in req.specifier:
            sys.exit(1)
PY
    doc=docs/machine-dependencies.md
    grep -Fq 'python3 -m pip install -r scripts/requirements-core.txt' "$doc" || fail "core instructions absent"
    for package in PyYAML jsonschema; do
      grep -E "^\\| .*\`?${package}\`? .*WARN" "$doc" >/dev/null || fail "$package warning absent from table"
    done
    ;;
  imports|regression)
    bin="$tmp/bin"
    tree="$tmp/tree"
    mkdir -p "$bin" "$tree"/{scripts,templates,bin} "$tmp/modules"
    cp scripts/{check-deps,resolve-root}.sh "$tree/scripts/"
    for cmd in bash cut dirname find readlink grep awk sed; do ln -s "$(command -v "$cmd")" "$bin/$cmd"; done
    for cmd in jq git codex claude yq agent-whoami op-fetch op tmux; do
      ln -s /usr/bin/false "$bin/$cmd"
    done
    ln -s /usr/bin/false "$tree/bin/autometta"
    cat > "$bin/python3" <<'PY'
#!/bin/sh
exec "$REAL_PYTHON" -S "$@"
PY
    chmod +x "$bin/python3"
    real_python="$(python3 -B -c 'import sys; print(sys.executable)')"
    [[ -x "$real_python" ]] || fail "cannot resolve PATH python3"
    printf 'Fixture interpreter %s -> %s\n' "$(command -v python3)" "$real_python"
    probe() {
      local rc=0
      out="$(cd "$tree" && env -i HOME="$tmp" PATH="$bin" REAL_PYTHON="$real_python" PYTHONPATH="$tmp/modules" \
        bash "$tree/scripts/check-deps.sh" 2>"$tmp/stderr")" || rc=$?
      [[ "$rc" == "$1" ]] || fail "$2 exit $rc, expected $1"
      [[ ! -s "$tmp/stderr" ]] || fail "$2 unexpected stderr"
      [[ ! -e "$tmp/cli-called" ]] || fail "$2 executed jsonschema CLI"
      [[ ! -d "$tmp/modules/__pycache__" ]] || fail "$2 wrote bytecode"
      [[ "$out" != *Traceback* ]] || fail "$2 leaked traceback"
    }
    row() {
      local lines
      lines="$(awk -v name="$2" '$2==name {print $1}' <<<"$out")"
      [[ "$lines" == "$1" ]] || fail "expected one $1 $2 row, got ${lines:-none}"
      if [[ "$1" == WARN ]]; then
        grep -E "^WARN $2 .*scripts/requirements-core[.]txt" <<<"$out" >/dev/null || fail "$2 remedy absent"
      fi
    }
    printf 'def safe_load(value): return value\n' > "$tmp/modules/yaml.py"
    printf 'class Draft202012Validator: pass\n' > "$tmp/modules/jsonschema.py"
    probe 0 complete
    row PASS python3
    if [[ "${1:-imports}" == regression ]]; then
      rm "$bin/python3"
      probe 1 interpreter
      row MISSING python3
      if grep -E '(^|[[:space:]])(PyYAML|jsonschema)([[:space:]]|$)' <<<"$out" >/dev/null; then
        fail "package results without interpreter"
      fi
    else
      row PASS PyYAML
      row PASS jsonschema
      printf 'raise ImportError("broken")\n' > "$tmp/modules/yaml.py"
      probe 0 import-error
      row WARN PyYAML
      row PASS jsonschema
      printf 'raise RuntimeError("broken")\n' > "$tmp/modules/yaml.py"
      probe 0 broken-yaml
      row WARN PyYAML
      row PASS jsonschema
      printf 'def safe_load(value): return value\n' > "$tmp/modules/yaml.py"
      : > "$tmp/modules/jsonschema.py"
      probe 0 missing-validator
      row PASS PyYAML
      row WARN jsonschema
      if grep -E '^WARN jsonschema .*fix-collect' <<<"$out" >/dev/null; then
        fail "CLI fallback advertised without CLI"
      fi
      cat > "$bin/jsonschema" <<'CLI'
#!/bin/sh
: > "$HOME/cli-called"
CLI
      chmod +x "$bin/jsonschema"
      probe 0 cli-only
      row PASS PyYAML
      row WARN jsonschema
      grep -E '^WARN jsonschema .*fix-collect' <<<"$out" >/dev/null || fail "CLI fallback scope absent"
      rm "$bin/jsonschema" "$tmp/modules/"*.py
      probe 0 absent
      if grep -E '^WARN jsonschema .*fix-collect' <<<"$out" >/dev/null; then
        fail "absent CLI advertised"
      fi
      row WARN PyYAML
      row WARN jsonschema
      [[ "$out" != *MISSING* ]] || fail "import warnings became mandatory"
    fi
    ;;
  *) fail "unknown case" ;;
esac
# AUTOMETTA-CONTRACT-END
echo "PASS 307 ${1:-imports}"
