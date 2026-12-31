-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_sales_price(p_workspace_id uuid, p_customer uuid, p_own jsonb, p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  -- the price a line of the seller [p_own] gets from a line of the terms: the one with VAT only where the seller takes just that rate from this
  -- customer, so that it stays the price before VAT the buyer ordered at; else that price before VAT
  select jsonb_strip_nulls(case when t.percent = (p_line #>> '{price_with_vat,percent}')::numeric
             and public.vat_split_net((p_line #>> '{price_with_vat,cents}')::bigint, t.percent) = (p_line ->> 'unit_price_cents')::bigint
      then jsonb_build_object('unit_price', trim_scale((p_line #>> '{price_with_vat,cents}')::numeric / 100)::text, 'basis', 'gross')
      else jsonb_build_object('unit_price', trim_scale((p_line ->> 'unit_price_cents')::numeric / 100)::text, 'basis', 'net') end)
    from (select 1) one
    left join lateral (select public.vat_rate_percent_at(public.draft_line_rate_id(w.id, p_own), public.workspace_today(w.id)) as percent
        from public.workspaces w cross join lateral public.standalone_invoice_buyer(w.id, p_customer) b(said)
       where w.id = p_workspace_id and p_line -> 'price_with_vat' is not null and w.vat_regime = 'vat_registered' and b.said ->> 'vat_treatment' in ('auto', 'domestic')
         and public.eu_country_code(b.said ->> 'country') = public.eu_country_code(w.country_code)) t on true
$function$
