-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilment_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if tg_table_name = 'service_fulfilments' and tg_op = 'UPDATE' then
    if (to_jsonb(new) - 'state' - 'revision' - public.system_column_names())
       is distinct from (to_jsonb(old) - 'state' - 'revision' - public.system_column_names()) then
      raise exception 'an engagement''s source and scope never change' using errcode = 'DKF05';
    end if;
    return new;
  end if;
  raise exception 'the history of an engagement is never changed or deleted' using errcode = 'DKF05';
end
$function$
