-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_day_report_v1(p_workspace_id uuid, p_till_id uuid, p_day_close_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_till public.counter_tills;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  select * into v_till from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id;
  if v_till.id is null or not exists (
       select 1 from public.counter_day_closes c
        where c.id = p_day_close_id and c.workspace_id = p_workspace_id and c.site_key = coalesce(v_till.site_id::text, '')) then
    raise exception 'not a day close of this business' using errcode = 'DKL14', detail = jsonb_build_object('reason', 'day_unknown')::text;
  end if;
  return public.counter_board_day_summary(public.counter_day_report_v1(p_workspace_id, p_day_close_id));
end;
$function$
