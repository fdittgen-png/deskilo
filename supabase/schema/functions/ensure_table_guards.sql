-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ensure_table_guards(p_table regclass, p_read_permissions text[] DEFAULT NULL::text[], p_write_permissions text[] DEFAULT NULL::text[])
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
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
$function$
