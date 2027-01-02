-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payments_left_open_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not coalesce(public.has_permission(p_workspace_id, 'issueInvoices'), false) then
    raise exception 'you may not match payments' using errcode = '42501';
  end if;
  return coalesce((
    with claimed as (
      select 'declared'::text as way, l.id as ledger_id, l.member_id, l.amount_cents, l.occurred_on, l.created_at,
             coalesce(e.payload ->> 'currency', w.currency_code) as currency, e.payload -> 'claim_outcome' -> 'left_out' as left_out
        from public.events e
        join public.workspaces w on w.id = e.workspace_id
        join public.ledger_entries l on l.event_id = e.id and l.kind = 'credit' and l.category = 'payment'
       where e.workspace_id = p_workspace_id and e.type = 'payment' and e.status = 'confirmed'
         and jsonb_typeof(e.payload -> 'claim_outcome' -> 'left_out') = 'array'
      union all
      -- a payment the provider took back left no money beside the invoice
      select 'online', l.id, l.member_id, l.amount_cents, l.occurred_on, l.created_at, pi.currency, pi.claim_outcome -> 'left_out'
        from public.payment_intents pi
        join public.ledger_entries l on l.id = pi.ledger_entry_id
       where pi.workspace_id = p_workspace_id and pi.status = 'captured'
         and jsonb_typeof(pi.claim_outcome -> 'left_out') = 'array'
    )
    select jsonb_agg(jsonb_build_object(
             'invoice_id', i.id, 'number', i.number, 'customer', i.member_name,
             'payment_id', c.ledger_id, 'payer_member_id', c.member_id, 'way', c.way, 'reason', x ->> 'reason',
             'amount_cents', c.amount_cents, 'left_cents', public.payment_left_cents(c.ledger_id), 'currency', c.currency,
             'paid_on', coalesce(c.occurred_on, public.book_local_day(p_workspace_id, c.created_at)))
             order by c.created_at, i.number, c.ledger_id)
      from claimed c
     cross join lateral jsonb_array_elements(c.left_out) x
      join public.invoices i on i.id = (x ->> 'invoice_id')::uuid and i.workspace_id = p_workspace_id
     where public.invoice_match_blocker(i.id) is null
       -- matched by hand with a part since: the payment did reach the invoice
       and not exists (select 1 from public.invoice_match_payments p where p.invoice_id = i.id and p.payment_ledger_id = c.ledger_id)
  ), '[]'::jsonb);
end;
$function$
