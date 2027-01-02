-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_cancel_terms_v1(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_b public.session_bookings;
  v_s public.sessions;
  v_d public.session_deposits;
  v_late boolean;
  v_costs boolean;
  v_kept boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                     and m.status = 'active') then
    perform public.refuse('DKN01', null, 'reading the terms of a cancellation is not allowed');
  end if;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.state <> 'cancelled';
  if v_b.id is null or not public.session_may_act_for(p_workspace_id, v_b.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id;
  select * into v_d from public.session_deposits d
   where d.booking_id = v_b.id and d.state = 'paid' and d.outcome is null and v_s.origin = 'appointment';
  -- late as the cancellation decides it: the person's side, past the free cancellation
  v_late := public.session_cancel_side(p_workspace_id, v_b.member_id) = 'person' and v_b.state = 'booked'
            and v_b.cancel_deadline is not null and public.business_now(p_workspace_id) > v_b.cancel_deadline;
  v_costs := v_late and public.session_booking_rule_costs(v_b.id, 'late_cost');
  v_kept := v_d.id is not null and v_costs and public.deposit_kept_treatment(p_workspace_id) <> 'returned';
  return jsonb_build_object('late', v_late, 'cancel_deadline', v_b.cancel_deadline,
    'deposit_minor', v_d.amount_minor, 'deposit_kept', v_kept,
    'arrhes', v_d.id is not null and public.deposit_is_arrhes(p_workspace_id),
    -- asked of the same decision as after the cancellation; once it has begun a person cancels nothing any more
    'charged_minor', case when v_s.starts_at > public.business_now(p_workspace_id)
                          then public.session_place_owes(v_b.id, 'cancelled', v_late, not v_kept) end,
    'currency', coalesce(v_d.currency, v_s.currency));
end;
$function$
