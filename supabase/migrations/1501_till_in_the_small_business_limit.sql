-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two functions for apps, small_business_turnover_v1 and small_business_till_told_v1; one table, small_business_till_told; helpers; two more
--  effects a threshold row may have; new versions of the rows of Germany and France and two new rows for France)
-- An app of the last release adds up the invoices itself, as before. It reads next_year and immediate rows only, whose amounts stay as they
-- were; the rows for goods have effects of their own, so it takes none of them for a limit of the turnover it knows.
--
-- The limit for small businesses is measured against everything a business sold: its invoices and the sales at its till.
--   * The day of an invoice is the day it was issued, the day of a sale at the till the day of its receipt, both on the clock of the business.
--   * Invoices count as they did in the app: net, not voided, without the settlements that only regroup invoices, credit notes taken off. An
--     invoice paid at the till counts once, as the invoice: the receipt of such a payment is no sale.
--   * A sale at the till counts whether or not a return holds it. The limit asks what was sold, not what was declared.
--   * What cannot be counted is named with its number. It is neither zero nor left out in silence.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) <> length(p_old) then
    raise exception 'anchor not found once: %', left(p_old, 80) using errcode = 'DKN02';
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── 1. the limits ────────────────────────────────────────────────────────
-- Two effects more: goods_next_year and goods_immediate are the limits a business that sells goods has for everything it sells. Where a country
-- has such a row, its next_year and immediate rows are the limits for services alone; elsewhere they hold for everything, as in Germany.
do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.tax_reference_valid(text, jsonb)'::regprocedure),
    $a$array['next_year', 'immediate', 'annual_operations', 'simplified_invoice', 'stamp_duty']$a$,
    $a$array['next_year', 'immediate', 'goods_next_year', 'goods_immediate', 'annual_operations', 'simplified_invoice', 'stamp_duty']$a$);
end
$patch$;

-- the version in force ends the day the next one begins
update public.tax_reference set valid_to = date '2025-01-01'
 where domain = 'threshold' and country = 'FR' and key in ('small_business_next_year', 'small_business_immediate')
   and valid_to is null and valid_from < date '2025-01-01';
update public.tax_reference set valid_to = date '2026-01-01'
 where domain = 'threshold' and country = 'DE' and key in ('small_business_next_year', 'small_business_immediate')
   and valid_to is null and valid_from < date '2026-01-01';

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('threshold', 'DE', 'small_business_immediate', '2026-01-01', '{"cents":10000000,"effect":"immediate","currency":"EUR"}'::jsonb, '§ 19 (1) UStG, gesetze-im-internet.de: the turnover of the running year; checked 29 December 2026', true),
('threshold', 'DE', 'small_business_next_year', '2026-01-01', '{"cents":2500000,"effect":"next_year","currency":"EUR"}'::jsonb, '§ 19 (1) UStG, gesetze-im-internet.de: the turnover of the year before; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_goods_immediate', '2025-01-01', '{"cents":9350000,"effect":"goods_immediate","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 130, 295, bofip.impots.gouv.fr: the limit for goods, the running year; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_goods_next_year', '2025-01-01', '{"cents":8500000,"effect":"goods_next_year","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 140, 160, bofip.impots.gouv.fr: goods and services together, the year before; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_immediate', '2025-01-01', '{"cents":4125000,"effect":"immediate","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 130, 295, bofip.impots.gouv.fr: the limit for services, the running year; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_next_year', '2025-01-01', '{"cents":3750000,"effect":"next_year","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 140, 160, bofip.impots.gouv.fr: services alone, the year before; checked 29 December 2026', true)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- ── 2. told once ─────────────────────────────────────────────────────────
-- Which limit of which year somebody has read to be passed only because the sales at the till count. Who and when are the system columns.
create table public.small_business_till_told (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  year int not null check (year between 2000 and 9998),
  limit_key text not null check (limit_key ~ '^[a-z_]{1,64}$'),
  unique (workspace_id, year, limit_key)
);
select public.ensure_system_columns('small_business_till_told');
select public.ensure_table_guards('public.small_business_till_told', array['viewFinances'], null);
comment on table public.small_business_till_told is
  'The limits for small businesses, by year, of which a person with manageBilling has confirmed that they were passed only because the sales at the till count. Written by small_business_till_told_v1 alone.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('small_business_till_told', 'viewFinances');
-- END EXPORT TABLE ROWS

-- ── 3. what was sold ─────────────────────────────────────────────────────
-- What a line of an invoice or of a receipt was sold as: goods, service, general where it says only that it is not a letting, or null where it
-- says nothing. A deposit is of the kind of what it was paid for.
create function public.sold_line_kind(p_line jsonb)
returns text language sql immutable set search_path = public as $fn$
  select case
           when 'goods' in (p_line #>> '{commercial,supply}', p_line ->> 'supply', p_line #>> '{commercial,sells}', p_line ->> 'sells',
                          p_line #>> '{commercial,deposit,for}') then 'goods'
           when 'service' in (p_line #>> '{commercial,sells}', p_line ->> 'sells') or p_line #>> '{commercial,deposit,for}' = 'service'
             or coalesce(p_line #>> '{commercial,supply}', p_line ->> 'supply') = 'property' then 'service'
           else coalesce(nullif(p_line #>> '{commercial,supply}', ''), nullif(p_line ->> 'supply', ''))
         end;
$fn$;

-- Everything a business sold in a year, one row per invoice and per receipt, net, in the order it was sold; a credit note and a correction are
-- below zero. unsaid is the part of services whose invoice does not say what it is. unread is what a receipt holds without saying whether it was
-- goods or a service: it is in neither. counted is false for what is in another currency than the business: its own total stands in foreign_minor.
create function public.small_business_sold(p_workspace_id uuid, p_year int)
returns table(sold_at timestamptz, day date, kind text, number text, currency text, counted boolean,
              goods bigint, services bigint, unsaid bigint, unread bigint, foreign_minor bigint)
language sql stable security definer set search_path = public as $fn$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency,
           make_date(p_year, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as since,
           make_date(p_year + 1, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as until
      from public.workspaces w where w.id = p_workspace_id
  )
  select i.issued_at, (i.issued_at at time zone ws.tz)::date, 'invoice', i.number, upper(coalesce(i.currency, ws.currency)), c.counted,
         g.goods, n.net - g.goods, case when l.any_unsaid then n.net - g.goods - l.said else 0 end, 0::bigint, i.total_cents::bigint
    from ws
    join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
     and i.issued_at >= ws.since and i.issued_at < ws.until
    cross join lateral (select upper(coalesce(i.currency, ws.currency)) = ws.currency as counted) c
    -- an invoice without its tax totals counts its charges, as the app did; a credit note without them what it gives back
    cross join lateral (select coalesce(public.kpi_invoice_net(i.vat_totals), case when i.total_cents < 0 then i.total_cents
             else (select coalesce(sum((e ->> 'amount_cents')::numeric::bigint) filter (where (e ->> 'amount_cents')::numeric > 0), 0)
                     from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) end)::bigint as net) n
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold = 'service'), 0)::bigint as said,
             coalesce(bool_and(x.sold = 'goods'), false) as all_goods, coalesce(bool_or(coalesce(x.sold, 'general') not in ('goods', 'service')), true) as any_unsaid
        from (select coalesce(public.sold_line_kind(e), 'general') as sold, public.invoice_line_net_cents(e) as net
                from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) x) l
    -- the total of the invoice stands: where every line is goods, a cent of rounding does not become a service
    cross join lateral (select case when l.all_goods then n.net else l.goods end as goods) g
  union all
  select r.finalized_at, (r.finalized_at at time zone ws.tz)::date, case r.kind when 'sale' then 'receipt' else 'correction' end, r.number,
         upper(r.currency), upper(r.currency) = ws.currency, s.sign * l.goods, s.sign * l.services, 0::bigint, s.sign * l.unread, s.sign * r.total_minor
    from ws
    join public.counter_receipts r on r.workspace_id = ws.id and r.state = 'finalized' and r.kind in ('sale', 'correction')
     and r.finalized_at >= ws.since and r.finalized_at < ws.until
    cross join lateral (select case r.kind when 'sale' then 1 else -1 end as sign) s
    -- at the till every catalogue item is goods or not, so a line that is not goods is a service there
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold <> 'goods'), 0)::bigint as services,
             coalesce(sum(x.net) filter (where x.sold is null), 0)::bigint as unread
        from (select public.sold_line_kind(k.frozen) as sold, k.net_minor as net from public.counter_receipt_lines k
               where k.workspace_id = ws.id and k.receipt_id = r.id) x) l;
$fn$;

-- The turnover of a business in a year against each limit its country has. Its caller has asked who may read it.
--   * Whoever sold goods has the limits for goods, for everything together, from the first goods on, and beside them the limits for services,
--     for the services alone. A business that sold services only has the limits for services. That both are measured in the running year
--     too is the project's reading of the French rule, which says it in these words for the year before.
--   * A limit is passed when the sum is over it: exactly at it is not passed.
--   * passed_on is the day the running sum was over the limit for the first time. A correction that brings the sum under it again does not
--     undo that: the day stands. A voided invoice is as if it had never been.
--   * passed_on_invoices is the same day without the till. Empty beside a passed_on, only the till's sales passed the limit.
create function public.small_business_turnover_of(p_workspace_id uuid, p_year int)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with ws as (
    select w.id, upper(w.currency_code) as currency, upper(btrim(coalesce(w.country_code, ''))) as country,
           -- the limits of a year are those in force at its end, and of the running year those of today
           least(make_date(p_year, 12, 31), (now() at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as on_day
      from public.workspaces w where w.id = p_workspace_id
  ), sold as materialized (
    select s.*, row_number() over (order by s.sold_at, s.kind collate "C", s.number collate "C") as n from public.small_business_sold(p_workspace_id, p_year) s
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
                              'amount_minor', case when s.counted then s.unread else s.foreign_minor end,
                              'reason', case when s.counted then 'kind' else 'currency' end) order by s.n), '[]'::jsonb)
                      from sold s where not s.counted or s.unread <> 0))
    from ws cross join sums;
$fn$;

-- What a business sold in a year, how much of it at the till, and the day each limit for small businesses was passed. For whoever may read all
-- of its invoices.
create function public.small_business_turnover_v1(p_workspace_id uuid, p_year int)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', null, 'you may not read the turnover');
  if p_year is null or p_year not between 2000 and 9998 then
    raise exception 'a year between 2000 and 9998' using errcode = 'DKN02', detail = 'year';
  end if;
  return public.small_business_turnover_of(p_workspace_id, p_year);
end;
$fn$;

-- Somebody has read that only the till's sales passed this limit in this year. Said twice it stays said once; of a limit that was not passed by
-- the till there is nothing to confirm.
create function public.small_business_till_told_v1(p_workspace_id uuid, p_year int, p_limit_key text)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', null, 'you may not confirm this');
  if p_year is null or p_year not between 2000 and 9998 then
    raise exception 'a year between 2000 and 9998' using errcode = 'DKN02', detail = 'year';
  end if;
  if exists (select 1 from public.small_business_till_told d where d.workspace_id = p_workspace_id and d.year = p_year and d.limit_key = p_limit_key) then
    return;
  end if;
  if not exists (select 1 from jsonb_array_elements(public.small_business_turnover_of(p_workspace_id, p_year) -> 'limits') l
                  where l ->> 'key' = p_limit_key and l ->> 'passed_on' is not null and l ->> 'passed_on_invoices' is null) then
    raise exception 'the till did not pass this limit' using errcode = 'DKN02', detail = 'limit';
  end if;
  insert into public.small_business_till_told (workspace_id, year, limit_key) values (p_workspace_id, p_year, p_limit_key)
  on conflict (workspace_id, year, limit_key) do nothing;
end;
$fn$;

revoke execute on function public.sold_line_kind(jsonb) from public, anon, authenticated;
revoke execute on function public.small_business_sold(uuid, int) from public, anon, authenticated;
revoke execute on function public.small_business_turnover_of(uuid, int) from public, anon, authenticated;
revoke execute on function public.small_business_turnover_v1(uuid, int) from public, anon;
grant execute on function public.small_business_turnover_v1(uuid, int) to authenticated;
revoke execute on function public.small_business_till_told_v1(uuid, int, text) from public, anon;
grant execute on function public.small_business_till_told_v1(uuid, int, text) to authenticated;

select public.set_deskilo_schema_version(1501);
