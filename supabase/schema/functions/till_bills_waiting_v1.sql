-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bills_waiting_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments' using errcode = 'DKN01';
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.feature_effective(p_workspace_id, 'purchases') then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('entry_id', k.id, 'day', public.till_bill_day(k), 'amount_cents', k.amount_minor, 'left_cents', public.till_bill_left(k),
             'currency', w.currency_code, 'purchase_id', d.id, 'reference', d.original_reference, 'supplier', coalesce(su.name, ''),
             'block', public.till_bill_block(k, v_me),
             'payments', coalesce((select jsonb_agg(jsonb_build_object('payment_id', p.id, 'paid_on', p.reported_paid_on, 'amount_cents', p.amount_cents)
                                                    order by p.reported_paid_on, p.id) from public.till_bill_hand_payments(k) p), '[]'::jsonb))
             order by k.created_datetime, k.id)
      from public.counter_cash_entries k
      join public.workspaces w on w.id = k.workspace_id
      join public.purchase_documents d on d.workspace_id = k.workspace_id and d.id = k.purchase_document_id
      left join public.suppliers su on su.workspace_id = d.workspace_id and su.id = d.supplier_id
     where k.workspace_id = p_workspace_id and k.purchase_document_id is not null and public.till_bill_left(k) > 0), '[]'::jsonb);
end;
$function$
