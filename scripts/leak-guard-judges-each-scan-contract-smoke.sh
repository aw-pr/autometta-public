#!/usr/bin/env bash
# Frozen contract for stage card 515. The comparison of added lines asks the
# strict and the personal scan separately about a renamed file, and calls a
# file binary only when the strict scanner skips it.
#
# The fixtures and assertions are card 501's, read from Git history. They run
# the candidate's own tick on throwaway repos with synthetic patterns.
#
# Usage: leak-guard-judges-each-scan-contract-smoke.sh [case|controls]
set -euo pipefail
IFS=$'\n\t'
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
wanted="${1:-}"
set --

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/515-leak-guard-judges-each-scan.md
fixture="$(mktemp)"
git -C "$root" show 5ea21436dfa62643edc44db3e92b1f003fb88dc4:scripts/leak-guard-compares-findings-contract-smoke.sh |
  sed -e '/^root=/d' -e '/^risks=/,$d' >"$fixture"
# shellcheck source=/dev/null
source "$fixture"
rm -f "$fixture"
fail() { printf 'FAIL: 515-leak-guard-judges-each-scan: %s\n' "$1" >&2; exit 1; }

both_lines() { printf 'line one\nline two\nline three\nabout %s\nabout %s\n' "$old_strict" "$old_personal"; }
# scanned FILE yes|no: the strict scanner's grep reads FILE as text, or skips it.
scanned() {
  local is=no
  ! grep -Iq '^' "$1" || is=yes
  [[ "$is" == "$2" ]] || die "setup: the scanner's view of $(basename "$1") is $is, not $2"
}
filler() { python3 -c 'print("filler line\n" * 5000, end="")'; }

# ---- a rename out of a path that one scan exempts ------------------------
base_one_exempt() { base_strict; mkdir -p "$repo/private"; both_lines >"$repo/private/n.md"; }
leaves_private() { git -C "$work" mv private/n.md pub.md; }
# The hook refuses this old path by its name, which says nothing of a scan.
base_named() { base_strict; mkdir -p "$repo/private"; both_lines >"$repo/private/n.log"; }
leaves_named() { git -C "$work" mv private/n.log pub.md; }
case_phrase_leaves_a_path_one_scan_exempts() { guarded one-exempt base_one_exempt leaves_private; refused pub.md; }
case_old_name_refused_by_the_hook_is_not_a_scan() { guarded named base_named leaves_named; refused pub.md; }

# ---- the scanner's view of a NUL byte ------------------------------------
base_late() { base_strict; { filler; printf 'a\0b\n'; } >"$repo/big.txt"; }
adds_after_late() { printf 'more: %s\n' "$new_strict" >>"$work/big.txt"; scanned "$work/big.txt" yes; }
adds_nul_and_phrase() { printf 'c\0d\nmore: %s\n' "$new_strict" >>"$work/big.txt"; scanned "$work/big.txt" yes; }
adds_on_the_nul_line() { printf 'e\0f %s\n' "$new_strict" >>"$work/big.txt"; scanned "$work/big.txt" yes; }
case_phrase_in_a_file_with_a_late_nul() {
  guarded late base_late adds_after_late; refused big.txt
  guarded late-both base_late adds_nul_and_phrase; refused big.txt
  guarded late-line base_late adds_on_the_nul_line; refused big.txt
}
# The scanner skipped the base's file and reads the candidate's.
nul_moves_late() { { filler; cat "$repo/blob.dat"; } >"$work/blob.dat"; scanned "$repo/blob.dat" no; scanned "$work/blob.dat" yes; }
case_skipped_file_that_is_now_read() { guarded now-read base_binary nul_moves_late; refused blob.dat; }
# The scanner read both, so the base's phrase stays old.
base_late_phrase() { base_strict; { filler; printf 'a\0b\nabout %s\n' "$old_strict"; } >"$repo/big.txt"; }
drops_nul() { { filler; printf 'about %s\nplain\n' "$old_strict"; } >"$work/big.txt"; scanned "$repo/big.txt" yes; scanned "$work/big.txt" yes; }
case_old_phrase_stays_old_without_the_late_nul() { guarded nul-gone base_late_phrase drops_nul; masked; }

# ---- controls ------------------------------------------------------------
base_open() { base_strict; both_lines >"$repo/n.md"; }
renames_open() { git -C "$work" mv n.md pub.md; }
case_rename_both_scans_read_is_old() { guarded open base_open renames_open; masked; }
# One scan has nothing to say about the old path. That makes nothing new.
base_strict_private() { base_strict; mkdir -p "$repo/private"; printf 'line one\nline two\nabout %s\n' "$old_strict" >"$repo/private/n.md"; }
case_strict_phrase_was_never_exempt() { guarded strict-only base_strict_private leaves_private; masked; }
stays_private() { git -C "$work" mv private/n.md private/m.md; }
case_rename_inside_the_exemption_is_old() { guarded inside base_one_exempt stays_private; masked; }

risks=(phrase-leaves-a-path-one-scan-exempts old-name-refused-by-the-hook-is-not-a-scan phrase-in-a-file-with-a-late-nul
  skipped-file-that-is-now-read old-phrase-stays-old-without-the-late-nul)
controls=(rename-both-scans-read-is-old strict-phrase-was-never-exempt rename-inside-the-exemption-is-old)
selected=()
for case_id in "${risks[@]}" "${controls[@]}"; do
  if [[ -z "$wanted" || "$case_id" == "$wanted" ]]; then selected+=("$case_id"); fi
done
if [[ "$wanted" == controls ]]; then selected=("${controls[@]}"); fi
(( ${#selected[@]} > 0 )) || fail "no such case: $wanted"
reasons=()
for case_id in "${selected[@]}"; do
  set +e
  ( set -e; "case_${case_id//-/_}" ) >"$scratch/$case_id.out" 2>"$scratch/$case_id.err"
  rc=$?
  set -e
  if (( rc != 0 )); then
    reasons+=("$case_id: $(grep -v '^[[:space:]]*$' "$scratch/$case_id.err" | tail -n 1 || true)")
  else
    printf 'PASS %s\n' "$case_id"
  fi
done
if (( ${#reasons[@]} > 0 )); then
  fail "$(IFS=';'; printf '%s' "${reasons[*]}")"
fi
# AUTOMETTA-CONTRACT-END

printf 'PASS: 515-leak-guard-judges-each-scan: %s case(s)\n' "${#selected[@]}"
