-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_tax_return(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(state text, kind text, authority text, level text, name text, percent numeric, base_cents bigint, tax_cents bigint, invoice_count integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null
     or not (public.has_permission(p_workspace_id, 'viewFinances')
             or public.has_permission(p_workspace_id, 'exportData')) then
    raise exception 'not allowed';
  end if;
  return query
  with inv as (
    select i.id, i.vat_totals
      from public.invoices i
      join public.workspaces w on w.id = i.workspace_id
     where i.workspace_id = p_workspace_id and i.voided_at is null
       and (i.issued_at at time zone w.timezone)::date between p_start and p_end
  ), e as (
    select inv.id, t.t
      from inv, lateral jsonb_array_elements(coalesce(inv.vat_totals, '[]'::jsonb)) t(t)
     where t.t ? 'jurisdiction'
  ), taxed as (
    select e.t ->> 'state' as st, 'taxable'::text as k, ''::text as au, ''::text as lv, ''::text as nm,
           0::numeric as pc, sum((e.t ->> 'net_cents')::bigint)::bigint as base,
           sum((e.t ->> 'vat_cents')::bigint)::bigint as tx, count(distinct e.id)::int as n
      from e where e.t ->> 'category' = 'S'
     group by 1
  ), tax as (
    select e.t ->> 'state', 'tax'::text, c.c ->> 'authority', c.c ->> 'level', c.c ->> 'name',
           (c.c ->> 'percent')::numeric,
           sum((c.c ->> 'base_cents')::bigint)::bigint, sum((c.c ->> 'tax_cents')::bigint)::bigint,
           count(distinct e.id)::int
      from e, lateral jsonb_array_elements(coalesce(e.t -> 'components', '[]'::jsonb)) c(c)
     where e.t ->> 'category' = 'S'
     group by 1, 3, 4, 5, 6
  ), other as (
    select e.t ->> 'state',
           case e.t ->> 'category'
             when 'E' then 'exempt_' || coalesce(nullif(e.t ->> 'exemption_basis', ''), 'statute')
             else 'outside' end,
           ''::text, ''::text, ''::text, 0::numeric,
           sum((e.t ->> 'net_cents')::bigint)::bigint, 0::bigint, count(distinct e.id)::int
      from e where e.t ->> 'category' in ('E', 'O')
     group by 1, 2
  )
  select x.*
    from (select * from taxed union all select * from tax union all select * from other) x
   order by 1, 2, 3, 5;
end;
$function$
