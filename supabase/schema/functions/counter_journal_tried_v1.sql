-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_tried_v1(p_entry_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspace uuid;
begin
  -- the lock makes a run that signs the entry at this moment go first or wait, so that no signed entry keeps a mark
  select e.workspace_id into v_workspace from public.counter_journal_entries e
   where e.id = p_entry_id and e.signature = '' and not public.business_at_rest(e.workspace_id) for share;
  if v_workspace is null then return; end if;
  insert into public.counter_journal_tries as t (entry_id, workspace_id, tried_at)
  values (p_entry_id, v_workspace, now()) -- real time: when a run tried
  on conflict (entry_id) do update set tried_at = excluded.tried_at;
end;
$function$
