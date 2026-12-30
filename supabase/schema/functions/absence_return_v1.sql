-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_return_v1(p_workspace_id uuid, p_request_id uuid, p_absence_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  a public.member_absences := public.absence_of(p_workspace_id, v_me, p_absence_id);
  v_done jsonb;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_return', md5(concat_ws('|', v_me, p_absence_id)));
  if v_done is not null then
    return v_done;
  end if;
  perform public.absence_unask(a.id, v_me);
  perform public.session_timetable_lock(p_workspace_id);
  select * into a from public.member_absences x where x.id = a.id for update;
  if a.state in ('requested', 'withdrawn', 'declined') then
    perform public.refuse('DKO19', jsonb_build_object('reason', 'state', 'state', a.state), 'only an absence that stands is ended');
  elsif a.starts_at > public.business_now(p_workspace_id) then
    perform public.refuse('DKO19', '{"reason": "not_begun"}'::jsonb, 'an absence to come is withdrawn');
  elsif a.state = 'ended' or a.ends_at <= public.business_now(p_workspace_id) then
    perform public.refuse('DKO19', '{"reason": "over"}'::jsonb, 'this absence is over');
  end if;
  update public.member_absences x
     set state = 'ended', ends_at = public.business_now(p_workspace_id), review_on = null,
         last_day = (select (public.business_now(p_workspace_id) at time zone w.timezone)::date from public.workspaces w where w.id = x.workspace_id)
   where x.id = a.id;
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(a.id));
end;
$function$
