-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_session_moves(p_workspace_id uuid, p_issuer_site_id uuid, p_tz text, p_unassigned boolean)
 RETURNS TABLE(close_id uuid, number text, final_at timestamp with time zone, loose boolean, day date, n integer, role text, qualifier text, reason text, amount bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.id, c.number, coalesce(c.happened_at, c.created_datetime), t.site_id is null, m.day, m.n, v.role, v.qualifier, v.reason, v.amount
    from public.counter_till_sessions s
    join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
    join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
    cross join lateral (
      select (coalesce(f.happened_at, f.created_datetime) at time zone p_tz)::date as day, 4 as n, 'customers' as role, null::text as qualifier, null::text as reason, f.amount_minor as amount
        from public.counter_refunds f where f.workspace_id = p_workspace_id and f.till_session_id = s.id and f.kind = 'cash'
      union all
      select (coalesce(k.happened_at, k.created_datetime) at time zone p_tz)::date, 5,
             -- The drawer does not settle the bill, so its payment may be recorded as well: the creditor is not
             -- debited here, the money waits until the two are linked.
             case when k.kind = 'paid_out' and k.reason = 'expense' and k.purchase_document_id is null then 'expenses' else 'clearing' end,
             case when k.purchase_document_id is not null then 'supplier_bill' when not (k.kind = 'paid_out' and k.reason = 'expense') then k.reason end,
             case when k.purchase_document_id is null then k.reason end,
             case when k.kind = 'paid_out' then k.amount_minor else -k.amount_minor end
        from public.counter_cash_entries k where k.workspace_id = p_workspace_id and k.session_id = s.id
      union all
      select c.business_date, 6, 'clearing', 'refused_sale', null, -(o.cash_given_minor - o.change_minor)
        from public.counter_offline_sales o where o.workspace_id = p_workspace_id and o.till_session_id = s.id and o.state = 'refused'
      union all select c.business_date, 7, 'cash_difference', null, null, -s.difference_minor
      union all select c.business_date, 8, 'clearing', 'cash_deposit', null, s.banked_minor) m
    cross join lateral (values (m.role, m.qualifier, m.reason, m.amount), ('cash', null, null, -m.amount)) v(role, qualifier, reason, amount)
   where s.workspace_id = p_workspace_id and m.amount <> 0 and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned));
$function$
