-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_line_agreed(p_workspace_id uuid, p_line jsonb, p_source text, p_returns text, p_order uuid, p_currency text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('price_source', a.e -> 'price_source',
           'list_unit_price', a.e -> 'list_unit_price', 'discount_percent', a.e -> 'discount_percent',
           'agreed_from', a.e -> 'agreed_from', 'negotiated_unit_price', a.e -> 'negotiated_unit_price'))
    from public.workspaces w
   cross join lateral (
      select q.e, coalesce(r.frozen #>> '{totals,currency}', w.currency_code) as currency from public.customer_quote_revisions r
       cross join lateral jsonb_array_elements(r.lines) q(e)
       where r.workspace_id = p_workspace_id and p_line #>> '{origin,kind}' = 'quote'
         and r.quote_id::text = p_line #>> '{origin,id}' and r.revision::text = p_line #>> '{origin,revision}'
         and q.e ->> 'line_id' = p_line #>> '{origin,line_id}'
      union all
      select o.e, public.customer_order_revision_currency(r) from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) o(e)
       where r.workspace_id = p_workspace_id and (r.order_id = p_order or r.order_id::text = p_returns)
         and r.status = 'confirmed' and r.superseded_at is null
         and o.e ->> 'line_id' = p_line ->> 'line_id') a
   where w.id = p_workspace_id and a.currency = coalesce(p_currency, w.currency_code)
     and a.e ->> 'price_source' = p_source
     -- two percentages may round to one price: the line must have been priced by the accepted one
     and (p_line ->> 'discount_percent' is null or a.e ->> 'discount_percent' = p_line ->> 'discount_percent')
     and public.document_line_price_facts(a.e) = public.document_line_price_facts(p_line)
   limit 1;
$function$
