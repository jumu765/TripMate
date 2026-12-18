-- Hardening: no function in the private schema is executable by PUBLIC/anon.
--
-- private.trip_is_open (created in 0009 after the blanket revoke) and the two
-- storage helpers (0010) kept PostgreSQL's default EXECUTE grant to PUBLIC.
-- anon could not reach them (it has no USAGE on schema private and the schema
-- is not exposed by the API), but grants should not rely on that alone.
-- Signed-in users keep their explicit grants from 0009 and 0010.
-- Privilege-only change: no tables, rows or policies are modified.

revoke execute on function
  private.trip_is_open(uuid),
  private.try_uuid(text),
  private.expense_in_trip(uuid, uuid)
from public, anon;

-- Belt and braces for anything created later in this schema by this role.
alter default privileges in schema private revoke execute on functions from anon;
