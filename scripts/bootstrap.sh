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

# Prints a local-service setting: infra/.env first, then the defaults in infra/.env.example.
infra_value() {
  local key="$1" file value=""
  for file in "$root/infra/.env" "$root/infra/.env.example"; do
    if [ -f "$file" ]; then
      value="$(grep -E "^${key}=" "$file" | tail -n 1 | cut -d= -f2-)"
      if [ -n "$value" ]; then
        printf '%s' "$value"
        return
      fi
    fi
  done
}

# Fills a fresh erp-api/.env with the local-service settings, so uploads and email work at once.
configure_api_env() {
  local env_file="$1" tmp
  tmp="$(mktemp)"
  awk \
    -v s3_endpoint="http://localhost:$(infra_value S3_PORT)" \
    -v s3_bucket="$(infra_value S3_BUCKET)" \
    -v s3_key="$(infra_value S3_ACCESS_KEY_ID)" \
    -v s3_secret="$(infra_value S3_SECRET_ACCESS_KEY)" \
    -v smtp_port="$(infra_value SMTP_PORT)" '
    /^S3_ENDPOINT=/ && s3_endpoint != "http://localhost:" { print "S3_ENDPOINT=" s3_endpoint; next }
    /^S3_BUCKET=/ && s3_bucket != "" { print "S3_BUCKET=" s3_bucket; next }
    /^S3_ACCESS_KEY_ID=/ && s3_key != "" { print "S3_ACCESS_KEY_ID=" s3_key; next }
    /^S3_SECRET_ACCESS_KEY=/ && s3_secret != "" { print "S3_SECRET_ACCESS_KEY=" s3_secret; next }
    /^SMTP_PORT=/ && smtp_port != "" { print "SMTP_PORT=" smtp_port; next }
    { print }
  ' "$env_file" >"$tmp"
  mv "$tmp" "$env_file"
}

echo "==> App setup"
for app in erp-api erp-web; do
  dir="$root/$app"
  if [ ! -f "$dir/package.json" ]; then
    echo "  - $app: no package.json, skipped"
    continue
  fi
  if [ -f "$dir/.env.example" ] && [ ! -f "$dir/.env" ]; then
    cp "$dir/.env.example" "$dir/.env"
    if [ "$app" = "erp-api" ]; then
      configure_api_env "$dir/.env"
      echo "  - $app: created .env from .env.example, with the local storage and email settings"
    else
      echo "  - $app: created .env from .env.example"
    fi
  fi
  echo "  - $app: installing dependencies"
  (cd "$dir" && pnpm install --frozen-lockfile --silent)
done

if [ "$services_up" = true ] && [ -f "$root/erp-api/package.json" ]; then
  echo "==> Database migrations"
  (cd "$root/erp-api" && pnpm db:migrate)

  echo "==> Object storage CORS"
  if grep -qE '^S3_ACCESS_KEY_ID=.+' "$root/erp-api/.env" 2>/dev/null; then
    (cd "$root/erp-api" && pnpm cli storage:setup)
  else
    echo "  ! S3 keys are empty in erp-api/.env. Fill them in, then run: cd erp-api && pnpm cli storage:setup"
  fi
fi

echo "==> Done"
echo "  API:    cd erp-api && pnpm dev          (http://localhost:3000/api/docs)"
echo "  Worker: cd erp-api && pnpm dev:worker   (jobs and email; mail lands in Mailpit, http://localhost:$(infra_value MAILPIT_UI_PORT))"
echo "  Web:    cd erp-web && pnpm dev          (http://localhost:5173; use --port <n> if it is taken)"
echo "  Seed data: cd erp-api && pnpm cli db:seed (password dev-seed-password)"
echo "  First admin: cd erp-api && pnpm cli bootstrap --email <email> --name \"<name>\" (after ORG-01)"
