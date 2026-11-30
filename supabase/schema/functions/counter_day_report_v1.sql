-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_day_report_v1(p_workspace_id uuid, p_day_close_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_close public.counter_day_closes;
begin
  if auth.uid() is null or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'not allowed to read the day report' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'counterTillSessions') then
    raise exception 'till sessions are off in this business' using errcode = 'DKG01';
  end if;
  select * into v_close from public.counter_day_closes c where c.id = p_day_close_id and c.workspace_id = p_workspace_id;
  if v_close.id is null then
    raise exception 'not a day close of this business' using errcode = 'DKL14', detail = jsonb_build_object('reason', 'day_unknown')::text;
  end if;
  return jsonb_build_object('day_close_id', v_close.id, 'number', v_close.number, 'business_date', v_close.business_date, 'report', v_close.report);
end;
$function$
