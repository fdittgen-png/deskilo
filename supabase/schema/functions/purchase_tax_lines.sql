-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_tax_lines(p_workspace_id uuid)
 RETURNS TABLE(purchase_id uuid, line_id uuid, day date, dated boolean, percent numeric, category text, tax_cents bigint, net_cents bigint, deductible_cents bigint, waits boolean, reason text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select w.id, w.currency_code, w.country_code, coalesce(nullif(w.timezone, ''), 'UTC') as tz
      from public.workspaces w where w.id = p_workspace_id
  ), docs as materialized (
    select d.id, public.purchase_day(d, ws.tz) as day,
           d.original_date is not null or d.received_on is not null as dated,
           case when d.kind = 'credit_note' then -1 else 1 end as sign,
           -- the supplier's country as it was at the approval, else the supplier's, else the business's own
           upper(btrim(coalesce(nullif(btrim(d.supplier_snapshot ->> 'country_code'), ''),
                                nullif(btrim(s.country_code), ''), ws.country_code, ''))) as country,
           -- from the document's cents to those of the business; empty where no rate was recorded
           case when d.currency = ws.currency_code then 1::numeric
                else x.rate * power(10::numeric, public.currency_minor_digits(ws.currency_code)
                                                 - public.currency_minor_digits(d.currency)) end as factor
      from ws
      join public.purchase_documents d on d.workspace_id = ws.id
      left join public.suppliers s on s.workspace_id = d.workspace_id and s.id = d.supplier_id
      left join public.document_exchange_rates x
        on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
       and x.currency = d.currency and x.functional_currency = ws.currency_code
     where d.state = 'approved' and d.kind in ('bill', 'credit_note')
       and not exists (select 1 from public.purchase_sources o
                        where o.workspace_id = d.workspace_id and o.purchase_id = d.id
                          and o.source_kind = 'expense_event' and o.role = 'origin')
  ), policies as materialized (
    select c.country, p.standard
      from (select distinct docs.country from docs) c
      cross join lateral public.vat_tax_point_policy(c.country) p
  ), taxed as (
    -- one line that cannot be counted keeps the whole document out, as an entry of the books is whole or not at all
    select l.*, bool_or(coalesce(l.tax_rate_percent, 0) <= 0) over w as unrated,
           bool_or(l.recoverable_tax_cents is null) over w as unshared,
           bool_or(coalesce(public.purchase_tax_off_rate(l.gross_cents, l.tax_rate_percent, l.tax_cents), false)) over w as off_rate
      from public.purchase_lines l
     where l.workspace_id = p_workspace_id and l.tax_cents > 0
    window w as (partition by l.purchase_id)
  )
  select docs.id, t.id, docs.day, docs.dated, trim_scale(t.tax_rate_percent),
         case when t.recognition_kind = 'asset' then 'asset' else 'S' end,
         docs.sign * t.tax_cents,
         docs.sign * round(t.net_cents * docs.factor)::bigint,
         docs.sign * round(t.recoverable_tax_cents * docs.factor)::bigint,
         t.is_service and policies.standard is not distinct from 'receipt',
         case when t.unrated then 'no_rate'
              when t.unshared then 'no_share'
              when t.off_rate then 'tax_not_rate'
              when docs.factor is null then 'no_exchange_rate' end
    from docs
    join taxed t on t.purchase_id = docs.id
    left join policies on policies.country = docs.country;
$function$
