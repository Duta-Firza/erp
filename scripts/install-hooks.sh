#!/usr/bin/env bash
# Points core.hooksPath to .githooks in the superproject and in every initialized submodule.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
canonical="$root/.githooks/commit-msg"

install_hooks() {
  local repo="$1" name="$2"
  if [ ! -e "$repo/.git" ]; then
    echo "  - $name: skipped (not initialized; run 'git submodule update --init')" >&2
    return
  fi
  if [ ! -d "$repo/.githooks" ]; then
    echo "  - $name: skipped (no .githooks directory)" >&2
    return
  fi
  chmod +x "$repo"/.githooks/*
  git -C "$repo" config core.hooksPath .githooks
  echo "  - $name: hooks installed"
  if [ "$repo" != "$root" ] && ! cmp -s "$canonical" "$repo/.githooks/commit-msg"; then
    echo "    warning: $name/.githooks/commit-msg differs from the superproject copy" >&2
  fi
}

install_hooks "$root" "erp"
for sub in erp-api erp-web; do
  install_hooks "$root/$sub" "$sub"
done
