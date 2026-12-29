-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_receipts(p_workspace_id uuid, p_from date, p_to date)
 RETURNS TABLE(payer_id uuid, grouped boolean, invoice_id uuid, part bigint, paid_at timestamp with time zone, day date, cents bigint, own_cents bigint, over_cents bigint, clearing jsonb, facts jsonb, period_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with zone as materialized (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz,
           (select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') from public.book_periods bp
             where bp.workspace_id = p_workspace_id and bp.days_in_utc) as utc_days
      from public.workspaces w where w.id = p_workspace_id
  ), marked as materialized (
    select bp.id, bp.period_from, bp.period_to, bp.closed_at from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.receipts_summed and bp.reopened_at is null
       and bp.period_from <= p_to and bp.period_to >= p_from
  ), standing as materialized (
    select s.*, public.posting_day(s.paid_at, z.tz, z.utc_days) as day, p.provider
      from public.invoice_standing_payments(p_workspace_id) s cross join zone z
      left join lateral (select pi.provider from public.payment_intents pi
                          where pi.ledger_entry_id = s.payment_ledger_id and pi.status in ('captured', 'reversed') limit 1) p on true
  ), own as (
    select h.payer_id, h.grouped, h.invoice_id, h.part, s.paid_at, s.day, h.cents + h.over_cents as cents, h.over_cents,
           -- a grouping paid through a provider is booked on the bank account
           case when s.provider is not null and not h.grouped and h.cents > 0
                then jsonb_build_array(jsonb_build_object('provider', s.provider, 'cents', h.cents))
                -- paid at the till: the cash and the card receipts, also for a grouping
                when s.payment_ledger_id is not null then public.till_receipt_split(p_workspace_id, h.payer_id, s.payment_ledger_id, s.day,
                  (sum(h.cents + h.over_cents) over (partition by h.payer_id, h."position" order by h.invoice_id) - h.cents - h.over_cents)::bigint,
                  h.cents + h.over_cents)
                else '[]'::jsonb end as clearing,
           -- a grouping's receipts name no bank line
           case when h.grouped then '{}'::jsonb else public.payment_bank_facts(p_workspace_id, h.invoice_id, h.payment_ledger_id) end
             || case when s.received_on <> s.day then jsonb_build_object('received_on', s.received_on) else '{}'::jsonb end as facts,
           (select m.id from marked m where s.day between m.period_from and m.period_to) as period_id
      from public.invoice_payment_shares(p_workspace_id) h
      join standing s on s.invoice_id = h.payer_id and s."position" = h."position"
     where h.moved_money and s.day between p_from and p_to
  ), known as (
    -- the last payment the books knew when the period was closed
    select distinct on (m.id, s.invoice_id) m.id as period_id, m.period_from, m.period_to, s.invoice_id as payer_id, s."position" as pos, s.paid_at, s.day, s.to_cents
      from marked m join standing s on coalesce((select p.booked_at from public.invoice_match_payments p
                                                 where p.invoice_id = s.invoice_id and p.payment_ledger_id = s.payment_ledger_id), s.paid_at) <= m.closed_at
     order by m.id, s.invoice_id, s."position" desc
  ), kept as (
    -- Only where that payment lies in the period does the period show the invoice: the sum so far, less what was paid
    -- from a kept credit note, which the former books left out too.
    select k.*, k.to_cents - n.note as sum, n.clearing
      from known k
      cross join lateral (
        select coalesce(sum(s.cents) filter (where s.from_note), 0)::bigint as note,
               coalesce((select jsonb_agg(jsonb_build_object('provider', g.provider, 'cents', g.cents) order by g.provider)
                           from (select q.provider, sum(q.cents)::bigint as cents from standing q
                                  where q.invoice_id = k.payer_id and q."position" <= k.pos and q.provider is not null and q.cents > 0 group by 1) g), '[]'::jsonb) as clearing
          from standing s where s.invoice_id = k.payer_id and s."position" <= k.pos) n
     where k.day between k.period_from and k.period_to and k.day between p_from and p_to
  )
  select o.payer_id, o.grouped, o.invoice_id, o.part, o.paid_at, o.day, case when o.period_id is null then o.cents else 0 end, o.cents,
         o.over_cents, o.clearing, o.facts, o.period_id
    from own o
  union all
  select k.payer_id, t.grouped, t.invoice_id, 1, k.paid_at, k.day, x.cents, 0, 0, case when t.grouped then '[]'::jsonb else k.clearing end,
         -- a sum of payments names the bank line only where the invoice has one, as before
         case when t.grouped then '{}'::jsonb else public.bank_line_facts(p_workspace_id, t.invoice_id) end, k.period_id
    from kept k
    join public.invoice_payment_targets(p_workspace_id) t on t.payer_id = k.payer_id
    cross join lateral (select case when t.grouped then greatest(least(t.owed_cents, k.sum - t.signed_from), 0) else k.sum end as cents) x
   where x.cents <> 0;
$function$
