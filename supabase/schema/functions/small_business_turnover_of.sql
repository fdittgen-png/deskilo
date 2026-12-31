-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.small_business_turnover_of(p_workspace_id uuid, p_year integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select w.id, upper(w.currency_code) as currency, upper(btrim(coalesce(w.country_code, ''))) as country,
           -- the limits of a year are those in force at its end, and of the running year those of today
           least(make_date(p_year, 12, 31), (public.business_now(p_workspace_id) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as on_day
      from public.workspaces w where w.id = p_workspace_id
  ), rule as materialized (
    select public.small_business_day_rule(ws.country, ws.on_day) as counts_on from ws
  ), sold as materialized (
    select s.*, row_number() over (order by s.sold_at, s.kind collate "C", s.number collate "C") as n
      from rule cross join lateral (
        select i.*, 'sold' as state from public.small_business_sold(p_workspace_id, p_year) i where rule.counts_on = 'issued'
        union all
        select p.* from public.small_business_sold_when_paid(p_workspace_id, p_year, rule.counts_on) p where rule.counts_on <> 'issued') s
  ), run as materialized (
    select s.day, sum(s.goods + s.services) over w as everything, sum(s.services) over w as services, bool_or(s.goods > 0) over w as with_goods,
           sum(case when s.kind = 'invoice' then s.goods + s.services else 0 end) over w as inv_everything,
           sum(case when s.kind = 'invoice' then s.services else 0 end) over w as inv_services,
           bool_or(s.kind = 'invoice' and s.goods > 0) over w as inv_with_goods
      from sold s where s.counted window w as (order by s.n)
  ), rows_of as (
    select t.key, t.value ->> 'effect' as effect, (t.value ->> 'cents')::bigint as cents, t.source, t.confirmed
      from ws join public.tax_reference t on t.domain = 'threshold' and t.country = ws.country and t.valid_from <= ws.on_day
       and (t.valid_to is null or t.valid_to > ws.on_day)
     where t.value ->> 'currency' = ws.currency and t.value ->> 'effect' in ('next_year', 'immediate', 'goods_next_year', 'goods_immediate')
  ), sums as (
    select coalesce(sum(s.goods), 0)::bigint as goods, coalesce(sum(s.services), 0)::bigint as services, coalesce(sum(s.unsaid), 0)::bigint as unsaid,
           coalesce(sum(s.goods) filter (where s.kind <> 'invoice'), 0)::bigint as till_goods,
           coalesce(sum(s.services) filter (where s.kind <> 'invoice'), 0)::bigint as till_services,
           coalesce(bool_or(s.goods > 0), false) as with_goods
      from sold s where s.counted
  ), limits as (
    select r.*, r.effect like 'goods\_%' as for_goods,
           case when r.effect like 'goods\_%' then 'everything' when exists (select 1 from rows_of g where g.effect like 'goods\_%') then 'services' else 'everything' end as measures
      from rows_of r
  )
  select jsonb_build_object(
    'version', 1, 'year', p_year, 'currency', ws.currency,
    'turnover_minor', sums.goods + sums.services, 'goods_minor', sums.goods, 'services_minor', sums.services,
    'till_minor', sums.till_goods + sums.till_services, 'till_goods_minor', sums.till_goods, 'till_services_minor', sums.till_services,
    -- the part of the services whose invoices do not say what they were for
    'unsaid_minor', sums.unsaid,
    'limits', (select coalesce(jsonb_agg(jsonb_build_object(
                 'key', l.key, 'effect', replace(l.effect, 'goods_', ''), 'measures', l.measures, 'for_goods', l.for_goods,
                 'limit_minor', l.cents, 'measured_minor', case l.measures when 'services' then sums.services else sums.goods + sums.services end,
                 'till_minor', case l.measures when 'services' then sums.till_services else sums.till_goods + sums.till_services end,
                 'passed_on', p.passed_on, 'passed_on_invoices', p.passed_on_invoices,
                 'till_told', exists (select 1 from public.small_business_till_told d where d.workspace_id = ws.id and d.year = p_year and d.limit_key = l.key),
                 'source', l.source, 'confirmed', l.confirmed) order by l.cents desc, l.key collate "C"), '[]'::jsonb)
                from limits l
                cross join lateral (
                  select min(r.day) filter (where case l.measures when 'services' then r.services else r.everything end > l.cents and (r.with_goods or not l.for_goods)) as passed_on,
                         min(r.day) filter (where case l.measures when 'services' then r.inv_services else r.inv_everything end > l.cents
                                                  and (r.inv_with_goods or not l.for_goods)) as passed_on_invoices
                    from run r) p
               where sums.with_goods or not l.for_goods),
    'not_counted', (select coalesce(jsonb_agg(jsonb_build_object('kind', s.kind, 'number', s.number, 'day', s.day, 'currency', s.currency,
                              'amount_minor', case when s.counted or s.state = 'undated' then s.unread else s.foreign_minor end,
                              'reason', case when s.state = 'undated' then 'payment_day' when s.counted then 'kind' else 'currency' end) order by s.n), '[]'::jsonb)
                      from sold s where s.state = 'undated' or (s.state = 'sold' and (not s.counted or s.unread <> 0))))
    -- where the day of issue counts, the answer is the one it always was
    || case when rule.counts_on = 'issued' then '{}'::jsonb
            else (select jsonb_build_object('counts_on', rule.counts_on, 'unpaid_minor', coalesce(sum(s.goods + s.services), 0), 'unpaid_count', count(*))
                    from sold s where s.state = 'unpaid')
              || (select jsonb_build_object(
                    'counts_on_confirmed', exists (select 1 from public.tax_reference t where t.domain = 'tax_point' and t.key = 'small_business' and t.country = ws.country
                                                     and t.valid_from <= ws.on_day and (t.valid_to is null or t.valid_to > ws.on_day) and t.confirmed),
                    'between_rules', coalesce(jsonb_agg(jsonb_build_object('number', b.number, 'day', b.day, 'amount_minor', b.missing) order by b.n), '[]'::jsonb),
                    'between_rules_minor', coalesce(sum(b.missing), 0))
                    -- an invoice stands once, with its goods and its money together
                    from (select s.number, s.day, min(s.n) as n, sum(s.goods + s.services) as missing from sold s where s.state = 'between'
                           group by s.sold_at, s.number, s.day having sum(s.goods + s.services) <> 0) b) end
    from ws cross join rule cross join sums;
$function$
