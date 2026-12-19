-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_bank_lines_v1(p_workspace_id uuid, p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sees_payments boolean;
  v_reads_bill boolean;
begin
  if public.mcp_is_delegated()
     or not public.feature_effective(p_workspace_id, 'bankImport')
     or not public.bank_statement_reader(p_workspace_id) then
    return jsonb_build_object('from', null, 'paid_by', '[]'::jsonb);
  end if;
  -- The gates of bank_statement_lines_v1: the payments made for who reads them; the line a bill was recorded from
  -- for who also reads the bill (the payments, paying bills or managing purchases).
  v_sees_payments := public.is_owner_of(p_workspace_id)
    or public.has_permission(p_workspace_id, 'viewFinances')
    or public.has_permission(p_workspace_id, 'recordOutgoingPayments');
  v_reads_bill := v_sees_payments or public.has_permission(p_workspace_id, 'managePurchases');
  return jsonb_build_object(
    'from', case when v_reads_bill then
             (select jsonb_build_object('id', l.id, 'statement_id', l.statement_id, 'booking_date', l.booking_date,
                      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
                      'counterparty_name', l.counterparty_name, 'reference', l.reference)
               from public.purchase_documents pd
               join public.bank_statement_lines l on l.id = pd.source_bank_line_id
              where pd.workspace_id = p_workspace_id and pd.id = p_purchase_id) end,
    'paid_by', case when not v_sees_payments then '[]'::jsonb else
             coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'statement_id', l.statement_id,
                      'booking_date', l.booking_date, 'value_date', l.value_date, 'amount_cents', l.amount_cents,
                      'currency', l.currency, 'counterparty_name', l.counterparty_name, 'reference', l.reference,
                      'paid_cents', x.paid_cents)
                      order by l.booking_date, l.position)
               from (select c.line_id, sum(a.amount_cents) as paid_cents
                       from public.purchase_obligations o
                       join public.purchase_settlement_allocations a
                         on a.workspace_id = o.workspace_id and a.obligation_id = o.id and a.kind = 'payment'
                        and not exists (select 1 from public.purchase_settlement_allocations r
                                         where r.original_allocation_id = a.id)
                       join lateral (select l2.id as line_id from public.bank_statement_lines l2
                                      where l2.outgoing_payment_id = a.payment_id
                                     union all
                                     select b.line_id from public.bank_line_payments b
                                      where b.outgoing_payment_id = a.payment_id) c on true
                      where o.workspace_id = p_workspace_id and o.purchase_id = p_purchase_id
                      group by c.line_id) x
               join public.bank_statement_lines l on l.id = x.line_id), '[]'::jsonb) end);
end;
$function$
