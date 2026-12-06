\set ON_ERROR_STOP on
SELECT 'CREATE DATABASE sales_marketing'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'sales_marketing')
\gexec
\connect sales_marketing
BEGIN;
SELECT pg_advisory_xact_lock(681447);
\ir 01_schema.sql
\ir 02_source.sql
\ir 03_transform.sql
\ir 04_checks.sql
COMMIT;
\ir 05_reports.sql
\ir 06_plans.sql
