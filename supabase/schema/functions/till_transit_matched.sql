-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_transit_matched(p_workspace_id uuid, p_issuer_site_id uuid, p_unassigned boolean, p_to date)
 RETURNS TABLE(qualifier text, amount bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select 'cash_deposit', m.amount_cents
    from public.till_deposit_matches m
    join public.counter_till_sessions s on s.id = m.session_id
    join public.counter_tills t on t.id = s.till_id
    join public.counter_day_closes c on c.id = s.day_close_id
   where m.workspace_id = p_workspace_id and m.received_on <= p_to and not public.till_day_left_out(p_workspace_id, c.business_date)
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
  union all
  select 'supplier_bill', p.amount_cents
    from public.till_bill_payments b
    join public.outgoing_payments p on p.id = b.outgoing_payment_id and p.state <> 'reversed'
    join public.counter_cash_entries k on k.id = b.cash_entry_id
    join public.counter_till_sessions s on s.id = k.session_id
    join public.counter_tills t on t.id = s.till_id
   where b.workspace_id = p_workspace_id and p.reported_paid_on <= p_to and s.day_close_id is not null
     and not public.till_day_left_out(p_workspace_id, public.till_bill_day(k))
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned));
$function$
