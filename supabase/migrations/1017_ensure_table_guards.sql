-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one helper; nothing stored changes, no existing table is touched)
--
-- #4399 -- a new table gets its guards from one call, as it gets its system columns from ensure_system_columns:
--   select public.ensure_table_guards('public.<table>', <read permissions>, <write permissions>);
-- What every table has carried by hand until now, the same each time:
--   * row level security on, and no grant to public, anon or authenticated but the ones below;
--   * a business's table (it has workspace_id): select for authenticated through the policy <table>_select -- the
--     business's members when [p_read_permissions] is null or empty, else whoever holds one of them in the business
--     (workspaces_permitting); and only when [p_write_permissions] names some, insert, update and delete through the
--     policies <table>_insert, <table>_update and <table>_delete for whoever holds one of them -- one per verb, so that
--     writing never lets anyone read: reading is <table>_select's alone. A table written only by its commands (security
--     definer) names none: no client writes it;
--   * a table without workspace_id is a personal surface: the restrictive personal_native_session policy, and no read
--     policy (the table's own migration adds one where a person reads it);
--   * on every table the restrictive mcp_delegated_deny: an assistant acting for a person (mcp_is_delegated) reads and
--     writes nothing.
-- Called again, it gives the same guards: each policy is dropped and made again. The policy names are the ones
-- assets/instance/policies.txt lists. From 1018 on a migration that creates a table calls it, and writes no
-- mcp_delegated_deny by hand (test/lint/table_guards_test.dart).

create or replace function public.ensure_table_guards(
  p_table regclass, p_read_permissions text[] default null, p_write_permissions text[] default null)
returns void language plpgsql set search_path = public as $fn$
declare
  v_name text;
  v_business boolean;
  v_read text;
  v_write text;
begin
  select c.relname into v_name from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where c.oid = p_table and n.nspname = 'public' and c.relkind = 'r';
  if v_name is null then
    raise exception 'ensure_table_guards: % is not a table of public', p_table using errcode = 'DK409';
  end if;
  v_business := exists (select 1 from pg_attribute a where a.attrelid = p_table and a.attname = 'workspace_id'
                          and not a.attisdropped);

  execute format('alter table %s enable row level security', p_table);
  execute format('revoke all on table %s from public, anon, authenticated', p_table);

  if v_business then
    v_read := case when coalesce(cardinality(p_read_permissions), 0) = 0 then 'public.is_member_of(workspace_id)'
                   else format('workspace_id in (select public.workspaces_permitting(%L::text[]))', p_read_permissions) end;
    execute format('grant select on table %s to authenticated', p_table);
    execute format('drop policy if exists %I on %s', v_name || '_select', p_table);
    execute format('create policy %I on %s for select to authenticated using (%s)', v_name || '_select', p_table, v_read);
    execute format('drop policy if exists %I on %s', v_name || '_insert', p_table);
    execute format('drop policy if exists %I on %s', v_name || '_update', p_table);
    execute format('drop policy if exists %I on %s', v_name || '_delete', p_table);
    if coalesce(cardinality(p_write_permissions), 0) > 0 then
      -- one policy per verb, never `for all`: a permissive policy for all would also let a writer read, and reading is
      -- the read policy's alone
      v_write := format('workspace_id in (select public.workspaces_permitting(%L::text[]))', p_write_permissions);
      execute format('grant insert, update, delete on table %s to authenticated', p_table);
      execute format('create policy %I on %s for insert to authenticated with check (%s)', v_name || '_insert', p_table, v_write);
      execute format('create policy %I on %s for update to authenticated using (%s) with check (%s)',
                     v_name || '_update', p_table, v_write, v_write);
      execute format('create policy %I on %s for delete to authenticated using (%s)', v_name || '_delete', p_table, v_write);
    end if;
  else
    execute format('drop policy if exists personal_native_session on %s', p_table);
    execute format('create policy personal_native_session on %s as restrictive for all to public '
                   'using ((select public.personal_native_session())) with check ((select public.personal_native_session()))',
                   p_table);
  end if;

  execute format('drop policy if exists mcp_delegated_deny on %s', p_table);
  execute format('create policy mcp_delegated_deny on %s as restrictive for all to authenticated '
                 'using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated())', p_table);
end;
$fn$;
revoke execute on function public.ensure_table_guards(regclass, text[], text[]) from public, anon, authenticated;

select public.set_deskilo_schema_version(1017);
