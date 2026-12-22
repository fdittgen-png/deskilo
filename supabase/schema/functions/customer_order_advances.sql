-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_advances(o customer_orders)
 RETURNS TABLE(event_id uuid, actor_member_id uuid, payment_id uuid, counted_minor bigint, left_minor bigint, recorded_at timestamp with time zone)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select e.id, e.actor_member_id, le.id,
         case when e.status = 'pending' or (le.id is not null and not g.gone)
              then (e.payload ->> 'amount_cents')::bigint else 0 end,
         case when le.id is not null and not g.gone
              then greatest(le.amount_cents - public.payment_used_cents(le.id), 0)::bigint else 0 end,
         p.created_datetime
    from public.customer_order_payments p
    join public.events e on e.id = p.event_id
    left join public.ledger_entries le
      on le.event_id = e.id and le.kind = 'credit' and le.category = 'payment' and e.status = 'confirmed'
   cross join lateral (
     select exists (select 1 from public.ledger_credit_moves m where m.from_credit_id = le.id)
         or exists (select 1 from public.counter_payment_reversals r where r.payment_ledger_id = le.id)
         or exists (select 1 from public.bank_line_payment_reversals b where b.payment_ledger_id = le.id) as gone) g
   where p.workspace_id = o.workspace_id and p.order_id = o.id;
$function$
