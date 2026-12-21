-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_issue(p_session sessions, p_booking session_bookings, p_percent integer, p_amount bigint, p_actor members)
 RETURNS session_deposits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_svc public.services;
  v_digits int := public.currency_minor_digits(p_session.currency);
  v_today date := public.workspace_today(p_session.workspace_id);
  v_draft public.standalone_invoice_drafts;
  v_invoice uuid;
  v_d public.session_deposits;
begin
  select * into v_svc from public.services s where s.workspace_id = p_session.workspace_id and s.id = p_session.service_id;
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  values (p_session.workspace_id, p_booking.member_id, v_today, v_today, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
    'line_id', gen_random_uuid(),
    'description', public.deposit_document_label(v_svc.name,
                     (select nullif(w.default_locale, '') from public.workspaces w where w.id = p_session.workspace_id),
                     public.deposit_is_arrhes(p_session.workspace_id)),
    'quantity', '1', 'unit_price', trim_scale(p_amount::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_svc.id, 'vat_rate_id', v_svc.vat_rate_id))))
  returning * into v_draft;
  perform pg_advisory_xact_lock(hashtext(p_session.workspace_id::text));
  v_invoice := public.standalone_invoice_issue_core(p_session.workspace_id, p_actor, v_draft);
  insert into public.session_deposits (workspace_id, session_id, booking_id, invoice_id, percent, amount_minor, currency,
                                       hold_until)
  values (p_session.workspace_id, p_session.id, p_booking.id, v_invoice, p_percent, p_amount, p_session.currency,
          p_session.hold_until)
  returning * into v_d;
  return v_d;
end;
$function$
