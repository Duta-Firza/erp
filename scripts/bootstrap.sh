#!/usr/bin/env bash
# Prepares a fresh clone of the superproject for development.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

echo "==> Initializing submodules"
git submodule update --init --recursive

echo "==> Installing git hooks"
"$root/scripts/install-hooks.sh"

echo "==> Checking toolchain"
check_tool() {
  local tool="$1" hint="$2"
  if command -v "$tool" >/dev/null 2>&1; then
    echo "  ✓ $tool $("$tool" --version 2>/dev/null | head -n 1)"
  else
    echo "  ✗ $tool not found — $hint"
  fi
}
check_tool node "install Node.js 24 LTS"
check_tool pnpm "run 'corepack enable' or install pnpm 10"
check_tool docker "install Docker (needed for local services)"
check_tool gh "install the GitHub CLI (used for PRs)"

if command -v node >/dev/null 2>&1; then
  node_major="$(node -p 'process.versions.node.split(".")[0]')"
  if [ "$node_major" -lt 24 ]; then
    echo "  ! Node.js $node_major detected; Node.js 24 LTS is required"
  fi
fi

echo "==> Local services (PostgreSQL, Redis, Garage, Mailpit)"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  "$root/scripts/services.sh" up
else
  echo "  ! Docker is not running. Start it, then run: scripts/services.sh up"
fi

echo "==> App setup"
echo "  App dependencies are added in FND-05 (erp-api) and FND-06 (erp-web)."
echo "  See docs/progress/PROGRESS.md for the current state."
