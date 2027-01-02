-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.appointment_terms_v1(p_workspace_id uuid, p_service_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sv public.services;
  v_minutes int;
  v_deposit bigint;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                     and m.status = 'active') then
    perform public.refuse('DKN01', null, 'reading the terms of an appointment is not allowed');
  end if;
  select t.duration_minutes into v_minutes from public.session_appointment_times(p_workspace_id, p_service_id) t;
  if v_minutes is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this service is not booked as an appointment');
  end if;
  select * into v_sv from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  -- the deposit as the booking computes it; none where the booking could not invoice one
  v_deposit := case when public.deposit_invoice_supported(p_workspace_id) then
    round(coalesce(v_sv.price_cents, 0) * coalesce(v_sv.session_deposit_percent,
      (public.setting_value(p_workspace_id, 'sessions.appointment_deposit_percent') #>> '{}')::int, 0) / 100.0)::bigint else 0 end;
  return jsonb_build_object(
    'duration_minutes', v_minutes, 'price_minor', v_sv.price_cents,
    'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id),
    'vat_included', public.workspace_charges_vat(p_workspace_id),
    'deposit_minor', v_deposit,
    'hold_until', case when v_deposit > 0 then public.business_now(p_workspace_id) + make_interval(mins =>
                    (public.setting_value(p_workspace_id, 'sessions.appointment_hold_minutes') #>> '{}')::int) end,
    'arrhes', public.deposit_is_arrhes(p_workspace_id));
end;
$function$
