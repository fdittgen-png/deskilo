-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- An update of the server writes the rows of every business, those at rest too: a new column gets its value everywhere, or the
-- update would be refused as a whole wherever one business rests. A migration says so around the statement:
--
--   select public.rest_lets_migration();
--   update public.workspaces set ...;
--   select public.rest_lets_nobody();
--
-- (perform inside a do block). The businesses rest on, and the next write to them is refused as before. Whoever applies a
-- migration owns the database and these functions; no role of an app, a job or a server function may call them.

-- Lets the statements that follow in this transaction write to every business that rests now. Reading the table also keeps
-- the lock of a reader on it until the transaction ends, so no business goes to rest or wakes in between.
create function public.rest_lets_migration()
returns void language plpgsql security definer set search_path = public as $fn$
begin
  -- not a right of a person: rights_used stays as it is
  perform set_config('deskilo.rest_lets',
                     array_to_string(array(select r.workspace_id from public.businesses_at_rest r order by r.workspace_id), ','), true);
end
$fn$;
revoke execute on function public.rest_lets_migration() from public, anon, authenticated, service_role;
comment on function public.rest_lets_migration() is
  'For migrations only: called before a statement that writes rows of businesses, so that it writes those at rest too. rest_lets_nobody follows right after the statement.';

-- Ends what rest_lets_migration began: from here on a write to a business at rest is refused again.
create function public.rest_lets_nobody()
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform set_config('deskilo.rest_lets', '', true);
end
$fn$;
revoke execute on function public.rest_lets_nobody() from public, anon, authenticated, service_role;
comment on function public.rest_lets_nobody() is
  'For migrations only: called right after the statement for which rest_lets_migration was called. A business at rest refuses every write again.';

select public.set_deskilo_schema_version(1560);
