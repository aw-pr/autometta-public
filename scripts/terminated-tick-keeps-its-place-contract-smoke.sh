#!/usr/bin/env bash
# Frozen contract for stage card 473. Card 450's test has a case that ends a
# subscriber's leading process with SIGTERM, and that case catches the defect
# card 450's first attempt had. Offline; runs card 450's own test in a copy.
#
# Usage: terminated-tick-keeps-its-place-contract-smoke.sh [owners|bites]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 473-terminated-tick-keeps-its-place: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/473-terminated-tick-keeps-its-place.md
smoke=scripts/fire-ends-without-a-slow-repo-contract-smoke.sh
card=stage-cards/450-fire-ends-without-a-slow-repo.md
old=sha256:95743c2a32a94d50aeae49be24a295139d55c4d051a2e35c1a7398723da6a652
new=sha256:1819dad5bc218acf14566dde832b4f6e9ab62d3a129455f7ce297816f63dd72e
card_before=055961f6cba924d4db1a63f4ca4b5e8f2d152b46e3adf1fa48aef4d32f1d3b78
case "$only" in ''|owners|bites) ;; *) fail "no case named $only" ;; esac

# The block is the one card 473 lists, and card 450 says so in a dated note at
# its end and changes nowhere else.
if [[ -z "$only" || "$only" == owners ]]; then
  got="$(bash "$root/scripts/check-contract-test-gate.sh" print "$root/$smoke")"
  [[ "$got" == "$new" ]] || fail "owners: $smoke is not amended as card 473 lists ($got)"
  python3 -I - "$root/$card" "$old" "$new" "$card_before" <<'PY' || fail "owners: card 450 does not record the amendment"
import hashlib, re, sys
path, old, new, before = sys.argv[1:]
text = open(path, encoding="utf-8").read()
declared = f"- **Assertions digest:** `{new}`\n"
if text.count(declared) != 1:
    sys.exit("the Assertions digest line does not give the new digest")
parts = re.split(r"\n## Amendment, (\d{1,2} [A-Z][a-z]+ 20\d\d)\n", text)
if len(parts) != 3:
    sys.exit("no single dated amendment heading")
body, _, note = parts
if re.search(r"^#", note, re.M):
    sys.exit("the note does not end the card")
note = " ".join(note.split())
for word in ("card 473", "a-terminated-tick-keeps-its-place", "SIGTERM", "the-fire-ends-without-it",
             "yes you can change any frozen tests as you see fir in this run.", old, new, "All as recommended (Recommended)",
             "policy yes: add a SIGTERM case to card 450's frozen test"):
    if word not in note:
        sys.exit(f"the note does not give: {word}")
restored = body.replace(declared, declared.replace(new, old))
if hashlib.sha256(restored.encode()).hexdigest() != before:
    sys.exit("card 450 changed beyond the digest and the note")
PY
  printf 'PASS owners\n'
fi

# Put the old defect back: the exit trap drops the record while the group works.
if [[ -z "$only" || "$only" == bites ]]; then
  mkdir "$scratch/tree"
  cp -R "$root/scripts" "$root/templates" "$root/bin" "$root/docs" "$scratch/tree/"
  python3 -I - "$scratch/tree/scripts/tick.sh" <<'PY' || fail "bites: setup: subscriber_finished is not where this test looks for it"
import sys
text = open(sys.argv[1], encoding="utf-8").read()
head = 'subscriber_finished() {\n  local rc="$1" path="$2" record="$3"\n'
if text.count(head) != 1:
    sys.exit(1)
open(sys.argv[1], "w", encoding="utf-8").write(text.replace(head, head + '  rm -f "$record" "$record.left"\n'))
PY
  rc=0
  said="$(bash "$scratch/tree/$smoke" a-terminated-tick-keeps-its-place 2>&1)" || rc=$?
  (( rc != 0 )) || fail "bites: card 450's test passes with the old defect back"
  [[ "$said" == *"a-terminated-tick-keeps-its-place: with two places, 2 subscribers were begun beside a terminated tick whose work was still running"* ]] \
    || fail "bites: card 450's test fails for another reason: $(tail -n 1 <<<"$said")"
  printf 'PASS bites\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: terminated-tick-keeps-its-place\n'
