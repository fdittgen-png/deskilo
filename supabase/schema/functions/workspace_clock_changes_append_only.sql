-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_changes_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- a business that is deleted takes its lines along; a person who is erased leaves the line without a name
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then return old; end if;
  if tg_op = 'UPDATE' and new.changed_by is null
     and to_jsonb(new) - 'changed_by' - public.system_column_names() = to_jsonb(old) - 'changed_by' - public.system_column_names() then
    return new;
  end if;
  perform public.refuse('DKT02', '{"reason": "history_stays"}', 'the record of chosen dates is only added to');
  return null;
end
$function$
