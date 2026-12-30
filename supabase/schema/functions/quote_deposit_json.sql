-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_deposit_json(p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'invoice_id', i.id, 'number', i.number, 'percent', d.percent, 'amount_minor', d.amount_minor,
           'net_minor', a.net, 'vat_minor', d.amount_minor - a.net, 'currency', d.currency,
           'credited_minor', c.credited, 'due_minor', s.due, 'given_up_minor', n.given_up,
           'state', case when s.due <= 0 and n.given_up > 0 then 'given_up' when s.due <= 0 then 'paid'
                         when q.awaiting then 'awaiting_approval'
                         when s.due < d.amount_minor - c.credited or n.state = 'partly' then 'partly' else 'unpaid' end,
           'asked_on', (d.asked_at at time zone w.timezone)::date, 'due_on', i.due_on,
           'paid_on', case when s.due <= 0 and n.given_up = 0 then (p.paid_at at time zone w.timezone)::date end) || jsonb_strip_nulls(jsonb_build_object('collective', public.invoice_collective_json(i.id)))
    from public.quote_deposit_standing(p_quote_id) d
    join public.invoices i on i.id = d.invoice_id
    join public.workspaces w on w.id = d.workspace_id
    cross join lateral (select sum(public.invoice_line_net_cents(l))::bigint as net from jsonb_array_elements(i.lines) l) a
    cross join lateral (select coalesce(-sum(n.total_cents), 0)::bigint as credited from public.invoices n
                         where n.workspace_id = i.workspace_id and n.credit_of_invoice_id = i.id and n.voided_at is null) c
    cross join lateral public.invoice_standing(i.id) n
    cross join lateral (select coalesce(n.collector_id, i.id) as id) f
    cross join lateral public.invoice_balance(f.id) b
    -- what was neither paid nor given up
    cross join lateral (select n.open as due) s
    -- payments that await their approval cover the rest, or a payment was recorded for this invoice that nobody has decided yet
    cross join lateral (select (b.waiting > 0 and b.to_collect <= 0) or exists (
        select 1 from public.events e
         where e.workspace_id = i.workspace_id and e.type = 'payment' and e.status = 'pending'
           and e.payload -> 'claim' @> jsonb_build_array(jsonb_build_object('invoice_id', f.id))) as awaiting) q
    -- the last confirmed payment: one made in parts is paid with its last part
    cross join lateral (select max(x.matched_at) as paid_at from (
        select m.matched_at from public.invoice_matches m where m.invoice_id = f.id and m.status = 'confirmed'
        union all select y.matched_at from public.invoice_match_payments y left join public.events e on e.id = y.event_id
         where y.invoice_id = f.id and e.status is distinct from 'pending') x) p
$function$
