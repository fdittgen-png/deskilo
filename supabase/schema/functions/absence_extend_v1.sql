-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_extend_v1(p_workspace_id uuid, p_request_id uuid, p_absence_id uuid, p_until date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  a public.member_absences := public.absence_of(p_workspace_id, v_me, p_absence_id);
  v_zone text;
  v_done jsonb;
  v_end timestamptz;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_extend',
    md5(concat_ws('|', v_me, p_absence_id, coalesce(p_until::text, '-'))));
  if v_done is not null then
    return v_done;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  v_end := (p_until + 1)::timestamp at time zone v_zone;
  perform public.session_timetable_lock(p_workspace_id);
  select * into a from public.member_absences x where x.id = a.id for update;
  if a.state = 'in_force' then
    if p_until is null or p_until <= (public.business_now(p_workspace_id) at time zone v_zone)::date then
      perform public.refuse('DKO19', '{"reason": "earlier"}'::jsonb, 'the next look is on a day to come');
    end if;
    update public.member_absences set review_on = p_until where id = a.id;
  elsif a.state = 'approved' and a.ends_at > public.business_now(p_workspace_id) then
    if v_end is null or v_end <= a.ends_at then
      perform public.refuse('DKO19', '{"reason": "earlier"}'::jsonb, 'a longer absence ends later');
    end if;
    perform public.absence_ask(a, v_me, p_until, v_end);
  elsif a.state in ('approved', 'ended') then
    perform public.refuse('DKO19', '{"reason": "over"}'::jsonb, 'this absence is over');
  else
    perform public.refuse('DKO19', jsonb_build_object('reason', 'state', 'state', a.state), 'only an absence that stands is made longer');
  end if;
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(a.id));
end;
$function$
