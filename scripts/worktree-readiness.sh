#!/usr/bin/env bash

worktree_dependency_mode() {
  local card_path="$1" declaration rc=0
  declaration="$(grep -E '^- \*\*Worktree dependencies(:|\*\*|$)' "$card_path")" || rc=$?
  case "$rc" in
    1) return 0 ;;
    0) ;;
    *) printf 'Cannot read worktree dependency metadata in %s\n' "$card_path" >&2; return 2 ;;
  esac
  if [[ "$declaration" != '- **Worktree dependencies:** local-copy' ]]; then
    printf 'Invalid Worktree dependencies in %s. Use "- **Worktree dependencies:** local-copy" once, or omit it.\n' "$card_path" >&2
    return 2
  fi
  printf '%s\n' local-copy
}

worktree_dependency_source() {
  local source_dir="$1/node_modules" resolved
  if [[ ! -d "$source_dir" || ! -r "$source_dir" || ! -x "$source_dir" ]] \
     || ! resolved="$(cd -P "$source_dir" 2>/dev/null && pwd -P)"; then
    printf 'Restore a readable node_modules directory at %s before dispatch.\n' "$source_dir" >&2
    return 1
  fi
  printf '%s\n' "$resolved"
}

worktree_exclude() {
  local work_dir="$1" pattern="$2" exclude_file
  exclude_file="$(git -C "$work_dir" rev-parse --path-format=absolute --git-path info/exclude)" || return 1
  mkdir -p "$(dirname "$exclude_file")" || return 1
  grep -qxF -- "$pattern" "$exclude_file" 2>/dev/null || printf '\n%s\n' "$pattern" >>"$exclude_file"
}

discard_dependency_staging() {
  local scratch="$1"
  if ! rm -rf -- "$scratch" 2>/dev/null; then
    # A recursive copy can inherit read-only directory modes from the source.
    find "$scratch" -type d -exec chmod u+rwx {} \; && rm -rf -- "$scratch"
  fi
}

clear_interrupted_dependency_staging() {
  local work_dir="$1" scratch
  [[ -d "$work_dir" && ! -L "$work_dir" ]] || return 0
  for scratch in "$work_dir"/.autometta-node-modules.*; do
    [[ -d "$scratch" && ! -L "$scratch" && -f "$scratch/.copy-in-progress" ]] || continue
    discard_dependency_staging "$scratch" || return 1
  done
}

provision_worktree_dependencies() (
  local source_dir="$1" work_dir="$2" scratch tracked destination
  destination="$work_dir/node_modules"
  tracked="$(git -C "$work_dir" ls-files -- node_modules)" || return 1
  if [[ -n "$tracked" || -e "$destination" || -L "$destination" ]]; then
    printf 'Cannot provision %s: the base checkout already defines node_modules. Free that path or omit local-copy.\n' "$destination" >&2
    return 1
  fi
  if ! worktree_exclude "$work_dir" '/node_modules' || ! worktree_exclude "$work_dir" '/.autometta-node-modules.*' \
     || ! git -C "$work_dir" check-ignore -q -- node_modules/; then
    printf 'Cannot exclude the dependency copy and staging directory in %s. Check Git exclude permissions and ignore overrides.\n' "$work_dir" >&2
    return 1
  fi

  # Stage on the same filesystem as the final path. Git ignores this scratch
  # directory even if the tick is killed before the exit trap can remove it.
  if ! scratch="$(mktemp -d "$work_dir/.autometta-node-modules.XXXXXX")"; then
    printf 'Cannot create dependency staging in %s. Check write permissions and available space.\n' "$work_dir" >&2
    return 1
  fi
  trap 'discard_dependency_staging "$scratch"' EXIT
  trap 'exit 1' HUP INT TERM
  if ! git -C "$work_dir" check-ignore -q -- "${scratch##*/}/"; then
    printf 'Git does not exclude %s. Check ignore overrides in the base checkout.\n' "$scratch" >&2
    return 1
  fi
  : >"$scratch/.copy-in-progress" || return 1

  local staged="$scratch/node_modules"
  local -a clone_flags
  case "${OSTYPE:-}" in
    darwin*) clone_flags=(-c) ;;
    *) clone_flags=(--reflink=always) ;;
  esac
  if ! cp -RP "${clone_flags[@]}" "$source_dir" "$staged" 2>/dev/null; then
    if ! discard_dependency_staging "$staged" || ! cp -RP "$source_dir" "$staged"; then
      printf 'Cannot copy node_modules from %s to %s. Check source permissions and available space, then retry.\n' "$source_dir" "$work_dir" >&2
      return 1
    fi
  fi

  # Resolve links as they will be after the final rename, using the staged
  # dependencies and the run worktree's packages.
  python3 -B - "$staged" "$destination" <<'PY'
import os
import stat
import sys
from collections import deque
from pathlib import Path

root, destination = map(Path, sys.argv[1:])
checkout = destination.parent.resolve()
modules = checkout / destination.name


def copied_path(path):
    if path.is_relative_to(modules):
        return root / path.relative_to(modules)
    return path


def workspace_target(entry, target):
    if not entry.is_relative_to(modules):
        return None
    parts = entry.relative_to(modules).parts
    if not (len(parts) == 1 or (len(parts) == 2 and parts[0].startswith('@'))):
        return None

    # A workspace entry must reach a package directly, without using another
    # symlink or stepping outside the checkout on the way.
    current = entry.parent
    for part in target.split('/'):
        if part == '..':
            if current == checkout:
                return None
            current = current.parent
        elif part not in ('', '.'):
            current = current / part
            path = copied_path(current)
            if path.is_symlink() or not path.is_dir():
                return None
    if current == checkout or current.is_relative_to(modules):
        return None
    manifest = current / 'package.json'
    if not manifest.is_symlink() and manifest.is_file():
        return current
    return None


def check_link(link):
    current = modules / link.parent.relative_to(root)
    pending = deque([link.name])
    followed = 0
    through_workspace = False
    while pending:
        part = pending.popleft()
        if part == '..':
            if current == checkout or (current == modules and not through_workspace):
                raise ValueError('target leaves the private copy')
            current = current.parent
        elif part not in ('', '.'):
            path = current / part
            physical = copied_path(path)
            if physical.is_symlink():
                target = os.readlink(physical)
                if os.path.isabs(target):
                    raise ValueError('absolute target')
                followed += 1
                if followed > 40:
                    raise ValueError('target has a symlink loop or too many hops')
                package = workspace_target(path, target)
                if package is not None:
                    through_workspace = True
                    current = package
                else:
                    pending.extendleft(reversed(target.split('/')))
            else:
                current = path


def raise_walk_error(error):
    raise error


try:
    if root.is_symlink() or not root.is_dir():
        sys.exit('The copied node_modules is not a real directory. Restore the source and retry.')
    for directory, dirs, files in os.walk(root, onerror=raise_walk_error):
        # Read-only source directories still need to be removable at teardown.
        mode = os.stat(directory).st_mode
        if not mode & stat.S_IWUSR:
            os.chmod(directory, mode | stat.S_IWUSR)
        for name in dirs + files:
            entry = Path(directory) / name
            if entry.is_symlink():
                try:
                    check_link(entry)
                except ValueError as error:
                    sys.exit(f'Unsafe node_modules symlink {entry.relative_to(root)} ({error}). '
                             'Restore it as a relative link inside node_modules, a workspace link or a local file.')
            elif not (entry.is_file() or entry.is_dir()):
                sys.exit(f'Unsupported dependency entry {entry.relative_to(root)}. '
                         'Restore node_modules with regular files and directories.')
    os.rename(root, destination)
except OSError as error:
    sys.exit(f'Cannot prepare the private node_modules at {destination}: {error}. '
             'Check file permissions and available space, then retry.')
PY
)

worktree_readiness_main() {
  if [[ $# -ne 2 ]]; then
    printf 'usage: %s REPO CARD\n' "$0" >&2
    return 2
  fi
  local mode
  mode="$(worktree_dependency_mode "$2")" || return $?
  [[ -n "$mode" ]] || return 0
  worktree_dependency_source "$1" >/dev/null
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  worktree_readiness_main "$@"
fi
