\set ON_ERROR_STOP on
-- Read-only role used by the Ask page (READONLY_DATABASE_URL).
-- The password is read from the READONLY_DB_PASSWORD environment variable so it
-- is never stored in this file. Run after 01_schema.sql and 02_sample_data.sql.
-- If the variable is unset, CREATE ROLE fails with a syntax error and nothing runs.
\getenv readonly_password READONLY_DB_PASSWORD

BEGIN;
CREATE ROLE steam_readonly LOGIN PASSWORD :'readonly_password';
GRANT USAGE ON SCHEMA steam_catalog TO steam_readonly;
GRANT SELECT ON ALL TABLES IN SCHEMA steam_catalog TO steam_readonly;
ALTER ROLE steam_readonly SET search_path = steam_catalog, public;
COMMIT;
