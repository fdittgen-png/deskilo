-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.privacy_records_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'a privacy record is retired, never deleted' using errcode = 'DKX06', detail = 'record_fixed';
  end if;
  if new.workspace_id <> old.workspace_id then
    raise exception 'a privacy record stays with its business' using errcode = 'DKX06', detail = 'record_fixed';
  end if;
  return new;
end;
$function$
