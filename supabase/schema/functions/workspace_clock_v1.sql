-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.workspace_clocks;
  v_stuck record;
begin
  if not (public.is_member_of(p_workspace_id) or public.is_platform_owner()) then
    perform public.refuse('DKN01', null, 'only who belongs to this business reads its clock');
  end if;
  select * into c from public.workspace_clocks w where w.workspace_id = p_workspace_id;
  select d.day, d.job, d.code, d.reason into v_stuck from public.workspace_clock_days d
   where d.workspace_id = p_workspace_id and d.outcome = 'failed' and d.counts and c.chosen_at is not null
     and d.day = (c.stands_at at time zone public.workspace_zone(p_workspace_id))::date + 1
   order by d.place limit 1;
  return jsonb_build_object(
    'workspace_id', p_workspace_id, 'revision', coalesce(c.revision, 0), 'time_zone', public.workspace_zone(p_workspace_id),
    'chosen_at', c.chosen_at, 'runs', coalesce(c.runs, false), 'now', public.business_now(p_workspace_id), 'real_now', now(),
    'days_left', coalesce(public.workspace_clock_days_open(c), 0),
    'stopped', case when v_stuck.day is not null then jsonb_build_object('day', v_stuck.day, 'job', v_stuck.job, 'code', v_stuck.code) || case when v_stuck.reason is null then '{}'::jsonb else jsonb_build_object('reason', v_stuck.reason) end end,
    'stays_test', c.workspace_id is not null, 'may_change', public.workspace_clock_may(p_workspace_id),
    'refusal', public.workspace_clock_refusal(p_workspace_id));
end
$function$
