-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A record's change time is never older than its last one, so two saves of one record at the same time both get through.
--
-- now() is the start of the transaction. A transaction that started first, waited until another one had created the record and
-- then changed it wrote a change time before the creation time, and system_columns_order refused the save. On an update the
-- change time is now the later one of now() and the one the record has.

-- restates 0184
create or replace function public.system_columns_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  j jsonb := to_jsonb(new);
  patch jsonb := '{}'::jsonb;
begin
  if tg_op = 'INSERT' then
    patch := patch || jsonb_build_object(
      'created_datetime', now(), 'created_by_user', auth.uid());
  else
    -- The creation stamp never moves.
    patch := patch || jsonb_build_object(
      'created_datetime', old.created_datetime,
      'created_by_user', old.created_by_user);
  end if;
  -- now() is the start of the transaction: one that waited for the record's creation or for another change started before it.
  patch := patch || jsonb_build_object(
    'modified_datetime', case when tg_op = 'UPDATE' then greatest(now(), old.modified_datetime) else now() end,
    'modified_by_user', auth.uid());
  if tg_table_name = 'workspaces' then
    patch := patch || jsonb_build_object('company_id', j->'id');
  elsif j ? 'workspace_id' then
    patch := patch || jsonb_build_object('company_id', j->'workspace_id');
  end if;
  if tg_table_name = 'sites' then
    patch := patch || jsonb_build_object('site_id', j->'id');
  elsif tg_table_name = 'members' then
    patch := patch || jsonb_build_object('site_id', j->'home_site_id');
  elsif j ? 'level_id' then
    patch := patch || jsonb_build_object('site_id',
      (select l.site_id from public.levels l where l.id = (j->>'level_id')::uuid));
  end if;
  new := jsonb_populate_record(new, patch);
  return new;
end;
$function$;
revoke execute on function public.system_columns_stamp() from public, anon;

select public.set_deskilo_schema_version(1396);
