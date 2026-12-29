-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_return_summary(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(lines jsonb, total_net_cents integer, total_vat_cents integer, invoice_count integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with a as (
    select * from public.vat_return_lines(p_workspace_id, p_start, p_end)
  ), ac as (
    -- every row of the return with the taxes it is made of (ord null: none known)
    select a.direction, a.correction, a.corrects, a.percent, a.category,
           a.invoice_id, a.net_cents, k.ord, k.scheme, k.authority, k.cpercent, k.tax
      from a
      left join lateral (
        select o.ord, o.c ->> 'scheme' as scheme, o.c ->> 'authority' as authority,
               (o.c ->> 'percent')::numeric as cpercent,
               round((o.c ->> 'tax_cents')::numeric * a.net_cents
                     / nullif((t.t ->> 'net_cents')::numeric, 0))::bigint as tax
          from public.invoices i
          cross join lateral jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) t(t)
          cross join lateral jsonb_array_elements(coalesce(t.t -> 'components', '[]'::jsonb))
               with ordinality o(c, ord)
         where a.direction = 'output' and i.id = a.invoice_id
           and (t.t ->> 'percent')::numeric = a.percent
           and coalesce(t.t ->> 'category', 'S') = a.category
        union all
        select o.ord, o.c ->> 'scheme', o.c ->> 'authority', (o.c ->> 'percent')::numeric,
               (o.c ->> 'tax_cents')::bigint
          from public.workspaces w
          cross join lateral jsonb_array_elements(coalesce(
                 public.vat_components_entry(w.country_code, a.percent,
                                             round((a.gross_cents - a.net_cents) * 100.0 / a.percent)::bigint,
                                             a.gross_cents - a.net_cents, p_end) -> 'components', '[]'::jsonb))
               with ordinality o(c, ord)
         where a.direction = 'input' and w.id = p_workspace_id
      ) k on true
  ), l as (
    select a.direction, a.correction, a.corrects, a.percent, a.category,
           sum(a.gross_cents)::bigint as gross, sum(a.net_cents)::bigint as net,
           count(distinct a.invoice_id)::int as n,
           coalesce(sum(a.gross_cents) filter (where a.direction = 'output' and a.invoice_id is null), 0)::bigint as till
      from a group by a.direction, a.correction, a.corrects, a.percent, a.category
  ), cg as (
    select ac.direction, ac.correction, ac.corrects, ac.percent, ac.category,
           ac.ord, ac.scheme, ac.authority, ac.cpercent, sum(ac.tax)::bigint as tax
      from ac where ac.ord is not null
     group by ac.direction, ac.correction, ac.corrects, ac.percent, ac.category,
              ac.ord, ac.scheme, ac.authority, ac.cpercent
  ), miss as (
    select ac.direction, ac.correction, ac.corrects, ac.percent, ac.category
      from ac where ac.ord is null
     group by ac.direction, ac.correction, ac.corrects, ac.percent, ac.category
  ), op as (
    -- The part of a taxed sale that is an exempt letting the seller opted
    -- to tax (CH art. 22 MWSTG: the bare letting frozen on the invoice,
    -- taxed): its rows' base in the share the property lines have of the
    -- invoice's lines at that rate.
    select a.correction, a.corrects, a.percent,
           sum(round(a.net_cents * s.share))::bigint as opted
      from a
      join public.invoices i on i.id = a.invoice_id
      cross join lateral (
        select sum((x.l ->> 'amount_cents')::numeric)
                 filter (where coalesce(x.l ->> 'supply', 'property') <> 'general')
               / nullif(sum((x.l ->> 'amount_cents')::numeric), 0) as share
          from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array'
                                         then i.lines else '[]'::jsonb end) x(l)
         where coalesce((x.l ->> 'vat_percent')::numeric, 0) = a.percent
      ) s
     where a.direction = 'output' and a.category = 'S'
       and coalesce((i.legal_snapshot #>> '{land_taxation,bare_letting}')::boolean, false)
     group by a.correction, a.corrects, a.percent
  ), j as (
    select l.*, d.period_start as c_start, d.period_end as c_end
      from l left join public.vat_declarations d on d.id = l.corrects
  )
  select coalesce((select jsonb_agg(
                     jsonb_build_object(
                       'percent', j.percent, 'category', j.category,
                       'gross_cents', j.gross, 'net_cents', j.net,
                       'vat_cents', j.gross - j.net, 'invoice_count', j.n)
                     || case when j.direction = 'input'
                          then jsonb_build_object('direction', 'input')
                          else '{}'::jsonb end
                     || case when j.till <> 0 then jsonb_build_object('till_gross_cents', j.till) else '{}'::jsonb end
                     || coalesce((
                          select jsonb_build_object('opted_net_cents', o.opted)
                            from op o
                           where j.direction = 'output' and j.category = 'S' and o.opted <> 0
                             and (o.correction, o.corrects, o.percent)
                                 is not distinct from (j.correction, j.corrects, j.percent)
                        ), '{}'::jsonb)
                     || case when j.correction then jsonb_build_object(
                          'correction', true, 'corrects', j.corrects,
                          'corrects_start', j.c_start, 'corrects_end', j.c_end)
                        else '{}'::jsonb end
                     || coalesce((
                          select case when count(*) = 0 then null else jsonb_build_object('components', jsonb_agg(
                                   jsonb_build_object(
                                     'scheme', g.scheme, 'authority', g.authority,
                                     'percent', g.cpercent, 'base_cents', j.net,
                                     'tax_cents', case when g.ord = g.last_ord
                                       then (j.gross - j.net) - g.prior else g.tax end)
                                   order by g.ord)) end
                            from (
                              select x.*, max(x.ord) over () as last_ord,
                                     coalesce(sum(x.tax) over (order by x.ord
                                       rows between unbounded preceding and 1 preceding), 0) as prior
                                from cg x
                               where (x.direction, x.correction, x.corrects, x.percent, x.category)
                                     is not distinct from
                                     (j.direction, j.correction, j.corrects, j.percent, j.category)
                            ) g
                           where not exists (select 1 from miss m
                                              where (m.direction, m.correction, m.corrects, m.percent, m.category)
                                                    is not distinct from
                                                    (j.direction, j.correction, j.corrects, j.percent, j.category))
                        ), '{}'::jsonb)
                   order by j.direction desc, j.correction, j.c_start,
                            j.percent desc, j.category)
                     from j), '[]'::jsonb),
         coalesce((select sum(l.net) from l
                    where l.direction = 'output' and l.category not in ('acquisition', 'abroad')), 0)::int,
         coalesce((select sum(case when l.direction = 'output' then l.gross - l.net
                                   else l.net - l.gross end) from l), 0)::int,
         (select count(distinct a.invoice_id) from a
           where a.direction = 'output' and a.category not in ('acquisition', 'abroad'))::int;
$function$
