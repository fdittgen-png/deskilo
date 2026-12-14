-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_holds_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_row public.retention_holds := case when tg_op = 'DELETE' then old else new end;
begin
  if auth.uid() is not null
     and ((tg_op <> 'INSERT' and old.doc_class is not distinct from 'client_record')
          or (tg_op <> 'DELETE' and new.doc_class is not distinct from 'client_record'))
     and not public.has_permission(v_row.workspace_id, 'administerClientRecords') then
    raise exception 'only whoever administers the client records holds them' using errcode = 'DKN01';
  end if;
  return v_row;
end;
$function$
