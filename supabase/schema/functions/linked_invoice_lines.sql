-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.linked_invoice_lines(p_invoice invoices)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', coalesce(x.l ->> 'kind', ''), 'text', coalesce(x.l ->> 'label', ''),
           'item_code', coalesce(x.c ->> 'item_code', x.l ->> 'item_code', ''),
           'quantity', x.qty, 'unit', coalesce(nullif(x.c #>> '{unit,label}', ''), x.c #>> '{unit,code}', ''),
           'unit_price', case when x.c #>> '{unit_price,basis}' = 'net'
                              then trim_scale((x.c #>> '{unit_price,amount}')::numeric
                                              / coalesce(nullif((x.c #>> '{unit_price,base_quantity}')::numeric, 0), 1))
                              else trim_scale(round(x.net / 100.0 / coalesce(nullif(abs(x.qty), 0), 1), 6)) end,
           'discount', coalesce(x.c -> 'discount', x.l -> 'discount'),
           'vat_percent', x.pct, 'net_cents', x.net, 'tax_cents', x.gross - x.net,
           'supply', case when coalesce(x.c ->> 'supply', x.l ->> 'supply') = 'goods' then 'goods' else 'service' end)
         order by x.n), '[]'::jsonb)
    from (
      select z.n, z.l, z.l -> 'commercial' as c, a.pct,
             coalesce(nullif(z.l #>> '{commercial,quantity}', '')::numeric, nullif(z.l ->> 'quantity', '')::numeric, 1) as qty,
             abs(a.gross) as gross,
             abs(coalesce((z.l #>> '{commercial,amounts,net_minor}')::bigint, round(a.gross * 100.0 / (100 + a.pct))::bigint)) as net
        from jsonb_array_elements(p_invoice.lines) with ordinality z(l, n)
       cross join lateral (select (z.l ->> 'amount_cents')::bigint as gross, coalesce((z.l ->> 'vat_percent')::numeric, 0) as pct) a
       where p_invoice.credit_of_invoice_id is not null or a.gross > 0 or a.pct > 0) x;
$function$
