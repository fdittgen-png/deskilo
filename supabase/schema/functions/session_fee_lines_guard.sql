-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_lines_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) - public.system_column_names() - 'member_id' - 'owner_known' end;
  v_new jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) - public.system_column_names() - 'member_id' - 'owner_known' end;
begin
  -- a business deleted takes its statements with it; a member deleted leaves the line without them
  if v_old is distinct from v_new
     and exists (select 1 from public.workspaces w where w.id = coalesce(new.workspace_id, old.workspace_id))
     and exists (select 1 from public.session_fee_statements t
                  where t.id in (old.statement_id, new.statement_id) and t.state = 'confirmed') then
    perform public.refuse('DKO18', '{"reason": "statement_confirmed"}'::jsonb, 'a confirmed statement is not changed');
  end if;
  return coalesce(new, old);
end;
$function$
