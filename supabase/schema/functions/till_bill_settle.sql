-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_settle(e counter_cash_entries, p_member_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o public.purchase_obligations;
  v_amount bigint;
  v_paid jsonb;
begin
  select * into o from public.purchase_obligations x where x.workspace_id = e.workspace_id and x.purchase_id = e.purchase_document_id for update;
  v_amount := least(public.till_bill_left(e), (public.purchase_obligation_json(o) ->> 'remaining_cents')::bigint);
  if o.creditor_kind = 'member' then
    v_paid := public.record_member_reimbursement_v1(e.workspace_id, o.id, v_amount, o.revision, md5(p_request_id::text || ':bill')::uuid,
                                                    public.till_bill_day(e), 'cash', '');
  else
    v_paid := public.record_supplier_payment_v1(e.workspace_id, o.id, v_amount, o.revision, md5(p_request_id::text || ':bill')::uuid,
                                                public.till_bill_day(e), 'cash', '');
  end if;
  insert into public.till_bill_payments (workspace_id, cash_entry_id, outgoing_payment_id, by_hand, request_id, actor_member_id)
  values (e.workspace_id, e.id, (v_paid ->> 'payment_id')::uuid, false, p_request_id, p_member_id);
  return jsonb_build_object('settled', true, 'amount_cents', v_amount, 'left_cents', public.till_bill_left(e), 'payment_id', v_paid -> 'payment_id');
end;
$function$
