-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_terms(p_workspace_id uuid, p_room_id uuid, p_purpose text, p_practitioner_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_quote jsonb;
  v_customer uuid;
  v_service uuid;
begin
  if p_purpose is distinct from 'own_work' or p_practitioner_id is null or not public.session_room_hire_on(p_workspace_id)
     or public.session_room_hire_employed(p_workspace_id, p_practitioner_id, p_starts_at) then
    return null;
  end if;
  v_quote := public.price_rule_quote(p_workspace_id, 'session_room', p_room_id, p_starts_at, p_ends_at, null, p_practitioner_id);
  if v_quote is null then
    perform public.refuse('DKO17', '{"reason": "no_hire_price"}'::jsonb, 'no hire price is set for this room');
  end if;
  select b.member_id into v_customer from public.session_practitioner_billing_customers b
   where b.workspace_id = p_workspace_id and b.practitioner_id = p_practitioner_id;
  if v_customer is null or not public.session_room_hire_customer_ok(p_workspace_id, v_customer) then
    perform public.refuse('DKO17', '{"reason": "no_billing_customer"}'::jsonb, 'link a billing customer first');
  end if;
  v_service := public.session_room_hire_service(p_workspace_id);
  if v_service is null then
    perform public.refuse('DKO17', '{"reason": "no_hire_service"}'::jsonb, 'no service is chosen to invoice the hire of a room as');
  end if;
  return v_quote || jsonb_build_object(
    'practitioner_id', p_practitioner_id, 'customer_member_id', v_customer, 'service_id', v_service,
    'holder_member_id', (select p.member_id from public.session_practitioners p
                          where p.workspace_id = p_workspace_id and p.id = p_practitioner_id),
    'room_id', p_room_id, 'starts_at', p_starts_at, 'ends_at', p_ends_at,
    'cancel_until', p_starts_at - make_interval(
      hours => (public.session_room_reserve_rules(p_workspace_id, p_room_id) ->> 'cancel_hours')::int),
    'late_share_percent', (public.setting_value(p_workspace_id, 'sessions.room_hire_late_share') #>> '{}')::int);
end;
$function$
