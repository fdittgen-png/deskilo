-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_courses_v1(p_workspace_id uuid, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caller uuid := public.session_caller_member(p_workspace_id);
  v_member uuid := coalesce(p_member_id, v_caller);
  v_vat boolean := public.workspace_charges_vat(p_workspace_id);
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() or v_member is null then
    return '[]'::jsonb;
  end if;
  if v_member is distinct from v_caller and not public.session_may_act_for(p_workspace_id, v_member) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to read the courses of this person');
  end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'course_series_id', c.id, 'title', c.title, 'service_id', c.service_id, 'occurrences', c.occurrences,
             'price_minor', coalesce(c.price_minor, sv.price_cents, 0), 'currency', w.currency_code,
             'vat_percent', case when v_vat then public.vat_rate_percent_at(
               coalesce(sv.vat_rate_id, public.workspace_default_vat_rate_id(p_workspace_id)),
               (coalesce(n.first_at, public.business_now(p_workspace_id)) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) end,
             'join_mode', case when n.on_request then 'request' else 'direct' end,
             'first_full_at', n.first_full_at,
             -- once enrolled, the amount agreed has it taken off already
             'deduct_minor', case when h.enrolment ->> 'state' = 'active' then 0
               else public.session_course_deduct_minor(p_workspace_id, c.id, v_member, w.currency_code) end,
             'sessions', coalesce(n.sessions, '[]'::jsonb), 'enrolment', h.enrolment)
             order by coalesce(n.first_at, public.business_now(p_workspace_id)), c.title, c.id), '[]'::jsonb)
      from public.session_course_series c
      join public.workspaces w on w.id = c.workspace_id
      join public.services sv on sv.workspace_id = c.workspace_id and sv.id = c.service_id
      cross join lateral (
        select min(s.starts_at) as first_at, bool_or(public.session_join_mode(s) = 'request') as on_request,
               -- a place the person has already is not in the way of the course
               min(s.starts_at) filter (where p.free = 0 and not exists (
                 select 1 from public.session_bookings b where b.session_id = s.id and b.member_id = v_member
                                                           and b.state not in ('cancelled', 'waiting'))) as first_full_at,
               jsonb_agg(jsonb_build_object('session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'places_left', p.free)
                         order by s.starts_at, s.id) as sessions
          from public.sessions s, lateral (select greatest(s.capacity - public.session_places_taken(s.id), 0) as free) p
         where s.workspace_id = p_workspace_id and s.course_series_id = c.id and s.state = 'scheduled' and s.starts_at > public.business_now(p_workspace_id)) n
      left join lateral (
        select jsonb_build_object('id', e.id, 'state', e.state, 'price_minor', e.price_minor, 'currency', e.currency,
                                  'open_minor', public.session_enrolment_open_minor(e.id),
                                  'paid_by', public.session_enrolment_paid_by(e.id), 'cancel_deadline', e.cancel_deadline) as enrolment
          from public.session_enrolments e
         where e.workspace_id = p_workspace_id and e.course_series_id = c.id and e.member_id = v_member
           and (public.session_enrolment_holds(e) or public.session_enrolment_open_minor(e.id) is not null)
         order by e.state, e.cancelled_at desc limit 1) h on true
     where c.workspace_id = p_workspace_id and (n.first_at is not null or h.enrolment is not null));
end;
$function$
