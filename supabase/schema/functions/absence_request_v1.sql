-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_request_v1(p_workspace_id uuid, p_request_id uuid, p_kind text, p_first_day date, p_last_day date, p_part text DEFAULT 'day'::text, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  v_person uuid := public.absence_person(p_workspace_id, v_me, p_member_id);
  v_zone text;
  v_done jsonb;
  v_middle timestamptz;
  a public.member_absences;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_request',
    md5(concat_ws('|', v_me, v_person, coalesce(p_first_day::text, '-'), coalesce(p_last_day::text, '-'), coalesce(p_part, '-'))));
  if v_done is not null then
    return public.absence_replay(v_done, p_kind);
  end if;
  if p_kind is null or p_kind not in ('leave', 'sick', 'other') then
    perform public.refuse('DKO19', '{"reason": "kind"}'::jsonb, 'an absence is leave, sick or other');
  end if;
  if p_part is null or p_part not in ('day', 'morning', 'afternoon') or (p_part <> 'day' and p_first_day <> p_last_day) then
    perform public.refuse('DKO19', '{"reason": "part"}'::jsonb, 'whole days, or the morning or the afternoon of one');
  end if;
  if p_first_day is null or p_last_day is null or p_last_day < p_first_day then
    perform public.refuse('DKO19', '{"reason": "dates"}'::jsonb, 'an absence has a first and a last day');
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  a.starts_at := p_first_day::timestamp at time zone v_zone;
  a.ends_at := (p_last_day + 1)::timestamp at time zone v_zone;
  if p_part <> 'day' then
    v_middle := public.absence_midday(p_workspace_id, v_person, p_first_day);
    if v_middle is null then
      perform public.refuse('DKO19', '{"reason": "no_hours"}'::jsonb, 'a day without hours has no half');
    elsif p_part = 'morning' then
      a.ends_at := v_middle;
    else
      a.starts_at := v_middle;
    end if;
  end if;
  if a.ends_at <= public.business_now(p_workspace_id) then
    perform public.refuse('DKO19', '{"reason": "past"}'::jsonb, 'this time is over');
  end if;
  insert into public.member_absences (workspace_id, member_id, kind, state, starts_at, ends_at, first_day, last_day, asked_by)
  values (p_workspace_id, v_person, p_kind, 'requested', a.starts_at, a.ends_at, p_first_day, p_last_day, v_me)
  returning * into a;
  perform public.absence_ask(a, v_me, a.last_day, a.ends_at);
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(a.id));
end;
$function$
