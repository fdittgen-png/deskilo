-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_rate_changed(p_draft standalone_invoice_drafts, p_preview jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with line as (
    select r.id, public.vat_rate_percent_at(r.id, least(p_draft.service_date, public.workspace_today(p_draft.workspace_id))) as percent
      from jsonb_array_elements(p_draft.lines) l
     cross join lateral (select public.draft_line_rate_id(p_draft.workspace_id, l) as id) r)
  select coalesce(p_preview -> 'missing' ? 'deposit_exceeds', false) and exists (
    select 1
      from public.order_deposits_standing(p_draft.origin_order_id, coalesce(p_draft.origin_quote_id,
             (select o.origin_quote_id from public.customer_orders o where o.id = p_draft.origin_order_id))) d
      join public.invoices i on i.id = d.invoice_id
     cross join lateral jsonb_array_elements(i.lines) l
     cross join lateral (select (l ->> 'vat_percent')::numeric as percent, (l #>> '{commercial,tax_facts,tax_point}')::date as day) t
     where case when public.deposit_rate_kept(p_draft.workspace_id) and exists (select 1 from line x where public.vat_rate_had(x.id, t.day, t.percent))
                then exists (select 1 from line x where x.percent <> t.percent and public.vat_rate_had(x.id, t.day, t.percent)
                                and public.deposit_paid_at_another_rate(i.id, x.id, t.day, t.percent))
                else not exists (select 1 from line x where x.percent = t.percent)
                     and exists (select 1 from line x cross join lateral public.vat_rate_family(x.id) f where f.percent = t.percent) end)
$function$
