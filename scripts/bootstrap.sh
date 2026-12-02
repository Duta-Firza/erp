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

services_up=false
echo "==> Local services (PostgreSQL, Redis, Garage, Mailpit)"
if [ "${SKIP_SERVICES:-}" = "1" ]; then
  echo "  - skipped (SKIP_SERVICES=1)"
elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  "$root/scripts/services.sh" up
  services_up=true
else
  echo "  ! Docker is not running. Start it, then run: scripts/services.sh up"
fi

echo "==> App setup"
for app in erp-api erp-web; do
  dir="$root/$app"
  if [ ! -f "$dir/package.json" ]; then
    echo "  - $app: no package.json, skipped"
    continue
  fi
  if [ -f "$dir/.env.example" ] && [ ! -f "$dir/.env" ]; then
    cp "$dir/.env.example" "$dir/.env"
    echo "  - $app: created .env from .env.example"
  fi
  echo "  - $app: installing dependencies"
  (cd "$dir" && pnpm install --frozen-lockfile --silent)
done

if [ "$services_up" = true ] && [ -f "$root/erp-api/package.json" ]; then
  echo "==> Database migrations"
  (cd "$root/erp-api" && pnpm db:migrate)
fi

echo "==> Done"
echo "  API: cd erp-api && pnpm dev      (http://localhost:3000/api/docs)"
echo "  Web: cd erp-web && pnpm dev      (http://localhost:5173)"
echo "  First admin: cd erp-api && pnpm cli bootstrap --email <email> --name \"<name>\" (after ORG-01)"
