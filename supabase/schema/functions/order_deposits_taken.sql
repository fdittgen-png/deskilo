-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposits_taken(p_order_id uuid, p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('percent', x.percent, 'category', x.category, 'for', x.kind, 'day', x.day, 'gross_minor', x.gross)
                            order by x.day, x.percent, x.category, x.kind), '[]'::jsonb)
    from (select (l ->> 'vat_percent')::numeric as percent, coalesce(l ->> 'vat_category', '') as category,
                 coalesce(l #>> '{commercial,deposit,for}', 'service') as kind, l #>> '{commercial,tax_facts,tax_point}' as day,
                 sum((l ->> 'amount_cents')::bigint + coalesce((
                   select sum((c ->> 'amount_cents')::bigint) from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
                    where n.workspace_id = i.workspace_id and n.credit_of_invoice_id = i.id and n.voided_at is null
                      and c #>> '{commercial,credits_line_id}' = l #>> '{commercial,line_id}'), 0))::bigint as gross
            from public.order_deposits_standing(p_order_id, p_quote_id) d
            join public.invoices i on i.id = d.invoice_id
           cross join lateral jsonb_array_elements(i.lines) l group by 1, 2, 3, 4) x
$function$
