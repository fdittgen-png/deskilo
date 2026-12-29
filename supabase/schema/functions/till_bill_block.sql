-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_block(e counter_cash_entries, p_member_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o public.purchase_obligations;
begin
  if not public.has_permission(e.workspace_id, 'recordOutgoingPayments') then return 'not_allowed'; end if;
  select * into o from public.purchase_obligations x where x.workspace_id = e.workspace_id and x.purchase_id = e.purchase_document_id;
  if o.id is null then return 'not_approved'; end if;
  if o.state = 'held' then return 'held'; end if;
  if o.state <> 'open' then return 'not_open'; end if;
  if o.currency <> (select w.currency_code from public.workspaces w where w.id = e.workspace_id) then return 'currency'; end if;
  if (public.purchase_obligation_json(o) ->> 'remaining_cents')::bigint <= 0 then return 'paid'; end if;
  if o.creditor_kind = 'member' and o.creditor_member_id = p_member_id
     and public.may_decide_own(e.workspace_id, 'recordOutgoingPayments', p_member_id,
           public.purchase_amount_functional(o.purchase_id, o.amount_cents, p_member_id)) is null then
    return 'other_person';
  end if;
  if o.creditor_kind = 'supplier' and public.purchase_needs_other_payer(o, p_member_id)
     and exists (select 1 from public.purchase_documents d where d.id = o.purchase_id and d.decided_by_member_id = p_member_id)
     and public.may_decide_own(e.workspace_id, 'recordOutgoingPayments', p_member_id) is null then
    return 'other_person';
  end if;
  if public.book_period_closed(e.workspace_id, public.till_bill_day(e)) then return 'period_closed'; end if;
  return null;
end;
$function$
