-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.small_business_split(p_lines jsonb, p_vat_totals jsonb, p_total bigint)
 RETURNS TABLE(net bigint, goods bigint, unsaid bigint, gross bigint)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select n.net, g.goods, case when l.any_unsaid then n.net - g.goods - l.said else 0 end, coalesce(l.gross, p_total)
    from (select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold = 'service'), 0)::bigint as said,
                 coalesce(bool_and(x.sold = 'goods'), false) as all_goods, coalesce(bool_or(coalesce(x.sold, 'general') not in ('goods', 'service')), true) as any_unsaid,
                 coalesce(sum(x.amount) filter (where x.amount > 0), 0)::bigint as charged, sum(x.amount)::bigint as gross
            from (select coalesce(public.sold_line_kind(e), 'general') as sold, public.invoice_line_net_cents(e) as net, (e ->> 'amount_cents')::numeric::bigint as amount
                    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e) x) l
    -- an invoice without its tax totals counts its charges, as the app did; a credit note without them what it gives back
    cross join lateral (select coalesce(public.kpi_invoice_net(p_vat_totals), case when p_total < 0 then p_total else l.charged end)::bigint as net) n
    -- the total of the invoice stands: where every line is goods, a cent of rounding does not become a service
    cross join lateral (select case when l.all_goods then n.net else l.goods end as goods) g;
$function$
