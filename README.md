# Postgres RLS School Starter (Synthetic / Phase 1)

PostgreSQL 16 / Supabase-style Row-Level Security (RLS) schema, hardening patches,
admin profile RPCs, and synthetic isolation tests for school portals.

## Run Order (Fresh Database / Staging Only)
1. `school-platform-schema.sql`
2. `school-platform-rls-staff.sql`
3. `school-platform-rls-hardening.sql`
4. `school-platform-rls-hardening-fix.sql`
5. `school-platform-admin-profiles-rpc.sql`

## Verification Scripts (Synthetic Data Only)
- `school-platform-seed-test.sql`
- `school-platform-admin-rpc-tests.sql`

## Notes
- Contains invented test data only; never commit real student, guardian, or staff records.
- Review `auth.users` synchronization and environment secrets before any production deployment.
