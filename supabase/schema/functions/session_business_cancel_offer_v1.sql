-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_business_cancel_offer_v1(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
  v_d public.session_deposits;
  v_arrhes boolean;
  v_sees boolean := public.has_permission(p_workspace_id, 'issueInvoices');
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select b.member_id into v_member from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.state <> 'cancelled';
  if v_member is null or not public.session_may_act_for(p_workspace_id, v_member)
     or public.session_cancel_side(p_workspace_id, v_member) <> 'business' then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  select * into v_d from public.session_deposits d where d.workspace_id = p_workspace_id and d.booking_id = p_booking_id;
  v_arrhes := v_d.id is not null and public.deposit_is_arrhes(p_workspace_id);
  return jsonb_build_object('booking_id', p_booking_id, 'deposit_state', v_d.state, 'arrhes', v_arrhes,
    'deposit_minor', case when v_sees then v_d.amount_minor end,
    'currency', case when v_sees then v_d.currency end,
    'compensation_minor', case when v_sees and v_arrhes and v_d.state = 'paid'
                                    and public.feature_effective(p_workspace_id, 'invoiceCreditNotes')
                               then v_d.amount_minor else 0 end);
end;
$function$
