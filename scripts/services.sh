#!/usr/bin/env bash
# Manages the local development services defined in infra/docker-compose.dev.yml.
#
# Usage: scripts/services.sh <command>
#   up            start every service and wait until all are healthy
#   down          stop the services and keep their data
#   reset --yes   stop the services and DELETE their data volumes (database, Redis, files)
#   ps            show service status
#   logs [svc]    follow the logs of every service, or of one
#   psql [role]   open psql as app (default), owner or superuser
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
compose=(docker compose -f "$root/infra/docker-compose.dev.yml")

# Read one value from infra/.env, falling back to the compose default.
env_value() {
  local key="$1" default="$2" value=""
  if [ -f "$root/infra/.env" ]; then
    value="$(sed -n "s/^${key}=//p" "$root/infra/.env" | tail -n 1)"
  fi
  printf '%s' "${value:-$default}"
}

command="${1:-}"
[ $# -gt 0 ] && shift

case "$command" in
  up)
    "${compose[@]}" up -d --wait
    "${compose[@]}" run --rm garage-init >/dev/null
    "${compose[@]}" ps
    ;;
  down)
    "${compose[@]}" down --remove-orphans
    ;;
  reset)
    if [ "${1:-}" != "--yes" ]; then
      echo "This deletes all local service data. Run again with --yes to confirm." >&2
      exit 1
    fi
    "${compose[@]}" down --volumes --remove-orphans
    ;;
  ps)
    "${compose[@]}" ps
    ;;
  logs)
    "${compose[@]}" logs -f "$@"
    ;;
  psql)
    db="$(env_value ERP_DB_NAME erp)"
    case "${1:-app}" in
      app) user=erp_app password="$(env_value ERP_APP_PASSWORD erp_app_dev)" ;;
      owner) user=erp_owner password="$(env_value ERP_OWNER_PASSWORD erp_owner_dev)" ;;
      superuser) user=postgres password="$(env_value POSTGRES_SUPERUSER_PASSWORD postgres_dev)" ;;
      *) echo "Unknown role '$1'. Use app, owner or superuser." >&2; exit 1 ;;
    esac
    "${compose[@]}" exec -e PGPASSWORD="$password" postgres psql -h 127.0.0.1 -U "$user" -d "$db"
    ;;
  *)
    sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "$command" ] || exit 1
    ;;
esac
