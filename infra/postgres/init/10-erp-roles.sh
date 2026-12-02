#!/usr/bin/env bash
# Creates the ERP database and its two roles. The postgres image runs this once, on the first start of
# an empty data volume. Staging and production (OPS-01, OPS-02) run the same script.
#
#   erp_owner  owns the database and the schema, and runs migrations
#   erp_app    the runtime role: no superuser, no BYPASSRLS, owns nothing, so RLS always applies
#
# Table and sequence privileges for erp_app come from the default privileges below, so every table that
# erp_owner creates in a migration is usable by erp_app without extra grants.
# See docs/01-architecture/multi-tenancy.md.
#
# erp-api mirrors this script in test/support/erp-roles.ts for Testcontainers, because its CI cannot
# see the superproject. Change both together.
set -euo pipefail

: "${ERP_DB_NAME:?ERP_DB_NAME is required}"
: "${ERP_OWNER_PASSWORD:?ERP_OWNER_PASSWORD is required}"
: "${ERP_APP_PASSWORD:?ERP_APP_PASSWORD is required}"

psql --no-psqlrc -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres \
  -v db="$ERP_DB_NAME" -v owner_password="$ERP_OWNER_PASSWORD" -v app_password="$ERP_APP_PASSWORD" <<'SQL'
CREATE ROLE erp_owner LOGIN PASSWORD :'owner_password'
  NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE erp_app LOGIN PASSWORD :'app_password'
  NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;

CREATE DATABASE :"db" OWNER erp_owner;
REVOKE ALL ON DATABASE :"db" FROM PUBLIC;
GRANT CONNECT, TEMPORARY ON DATABASE :"db" TO erp_app;

\connect :"db"

-- Only the two ERP roles may use the public schema. erp_owner owns it, so it can create objects there.
ALTER SCHEMA public OWNER TO erp_owner;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO erp_app;

ALTER DEFAULT PRIVILEGES FOR ROLE erp_owner IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO erp_app;
ALTER DEFAULT PRIVILEGES FOR ROLE erp_owner IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO erp_app;
ALTER DEFAULT PRIVILEGES FOR ROLE erp_owner IN SCHEMA public
  GRANT EXECUTE ON FUNCTIONS TO erp_app;
SQL

echo "erp roles: created database \"$ERP_DB_NAME\" with roles erp_owner and erp_app"
