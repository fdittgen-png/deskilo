-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_statement_lines_v1(p_statement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sees_payments boolean;
  v_ws uuid;
begin
  select s.workspace_id into v_ws from public.bank_statements s where s.id = p_statement_id;
  -- An unknown statement reads as one the caller may not read: a uuid
  -- tells nobody whether it exists.
  if v_ws is null then raise exception 'you may not read the bank statements' using errcode = '42501'; end if;
  perform public.bank_import_actor(v_ws, 'read');
  -- The payments reported as made are read by those who read them
  -- anywhere (outgoing_payments_select): the finances or their recorder.
  v_sees_payments := public.is_owner_of(v_ws)
    or public.has_permission(v_ws, 'viewFinances')
    or public.has_permission(v_ws, 'recordOutgoingPayments');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', l.id, 'position', l.position, 'booking_date', l.booking_date,
      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
      'transaction_id', l.transaction_id, 'counterparty_name', l.counterparty_name,
      'counterparty_iban', l.counterparty_iban, 'reference', l.reference,
      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
      'status', public.bank_line_status(l),
      'resembles_line_id', l.resembles_line_id,
      'invoice_id', l.invoice_id,
      'invoice_number', (select i.number from public.invoices i where i.id = l.invoice_id),
      'outgoing_candidates', case
        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'paid_on', p.reported_paid_on,
                     'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''))
                     order by p.reported_paid_on desc)
                     from public.outgoing_payments p
                    where p.workspace_id = l.workspace_id and p.state = 'reported'
                      and p.currency = l.currency and p.amount_cents = -l.amount_cents), '[]'::jsonb)
        else '[]'::jsonb end)
      order by l.position)
      from public.bank_statement_lines l where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$
