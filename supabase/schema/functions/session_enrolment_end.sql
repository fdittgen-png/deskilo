-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_end(p_enrolment_id uuid, p_side text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e public.session_enrolments;
  v_late_cost text;
  v_late boolean;
begin
  select * into v_e from public.session_enrolments e where e.id = p_enrolment_id and e.state = 'active' for update;
  if v_e.id is null then
    return;
  end if;
  select r.rules ->> 'late_cost' into v_late_cost from public.session_course_series c
    join public.session_rule_versions r on r.workspace_id = c.workspace_id and r.service_id = c.service_id
   where c.id = v_e.course_series_id and r.version = v_e.rule_version;
  v_late := p_side = 'person' and coalesce(public.business_now(v_e.workspace_id) > v_e.cancel_deadline, false);
  update public.session_enrolments
     set state = 'cancelled', cancelled_at = public.business_now(v_e.workspace_id), cancelled_side = p_side, cancelled_late = v_late,
         cancelled_by = (select m.id from public.members m where m.workspace_id = v_e.workspace_id and m.user_id = auth.uid()),
         price_kept = p_side = 'person' and v_e.price_minor is not null
           and (public.business_now(v_e.workspace_id) >= v_e.first_starts_at or (v_late and coalesce(v_late_cost, 'credit') <> 'nothing'))
   where id = v_e.id
  returning * into v_e;
  if not v_e.price_kept then
    perform public.session_invoice_credit(v_e.workspace_id, i.id) from public.session_enrolment_charged(v_e.id) as i(id);
  end if;
end;
$function$
