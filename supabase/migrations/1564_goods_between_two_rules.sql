-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (small_business_turnover_v1 says three things more where another day than that of the issue counts; an app of the last release does not read them)
--
-- The answer about the limit for small businesses names what no year counts, and says whether the rule of the day is confirmed.
--
--   * Each year counts by its own rule. Where a rule that asks for the day of the invoice is followed by one that asks for another day, an invoice
--     of the new year can lose a part to neither: goods delivered before that year, and money that came in before it. The part stays out of both
--     years: the invoice is named once, with what is missing of it without VAT, and the sum of all of them.
--   * The part that money paid is the share the turnover takes of it, so what counts and what is named come to the net of the invoice.
--   * Where a rule turns is read from the reference data, for any country and year.
--   * An invoice that counts when it is issued by the new rule too loses nothing.
--   * A country or a year that counts by the day of issue keeps its answer to the byte.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

do $patch$
begin
  -- a row of the state 'between' is in no sum and in no other list
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.small_business_sold_when_paid(uuid,integer,text)'::regprocedure),
    $a$           upper(btrim(coalesce(w.country_code, ''))) as country,
$a$,
    $n$           upper(btrim(coalesce(w.country_code, ''))) as country,
           -- the rule the year before was counted by: that of its last day
           public.small_business_day_rule(w.country_code, make_date(p_year - 1, 12, 31)) = 'issued' as turned,
$n$),
    $a$    select p.invoice_id, d.issued_at, p.since_cents, p.to_cents, p.size, 'undated' from parts p$a$,
    $n$    -- money of before a year that has a new rule, for an invoice of that year: the old rule asked for the invoice, the new one asks for the money
    select p.invoice_id, d.issued_at, p.since_cents, p.to_cents, p.size, 'between' from ws join parts p on ws.turned and coalesce(p.at, p.by_at) < ws.since and p.to_cents > p.since_cents
      join docs d on d.id = p.invoice_id and d.currency = ws.currency and d.issued_at >= ws.since and d.issued_at < ws.until
    union all
    select p.invoice_id, d.issued_at, p.since_cents, p.to_cents, p.size, 'undated' from parts p$n$),
    $a$  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind,$a$,
    $n$  union all
  -- goods delivered before such a year and invoiced in it, whether they are paid or not
  select d.issued_at, (d.issued_at at time zone ws.tz)::date, 'invoice', d.number, d.currency, false, v.goods, v.net - v.goods, v.unsaid, 0::bigint, 0::bigint, 'between'
    from ws join delivered v on ws.turned and v.due_on < make_date(p_year, 1, 1)
    join docs d on d.id = v.id and d.currency = ws.currency and d.issued_at >= ws.since and d.issued_at < ws.until
  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind,$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.small_business_turnover_of(uuid,integer)'::regprocedure),
    $a$                    from sold s where s.state = 'unpaid') end
$a$,
    $n$                    from sold s where s.state = 'unpaid')
              || (select jsonb_build_object(
                    'counts_on_confirmed', exists (select 1 from public.tax_reference t where t.domain = 'tax_point' and t.key = 'small_business' and t.country = ws.country
                                                     and t.valid_from <= ws.on_day and (t.valid_to is null or t.valid_to > ws.on_day) and t.confirmed),
                    'between_rules', coalesce(jsonb_agg(jsonb_build_object('number', b.number, 'day', b.day, 'amount_minor', b.missing) order by b.n), '[]'::jsonb),
                    'between_rules_minor', coalesce(sum(b.missing), 0))
                    -- an invoice stands once, with its goods and its money together
                    from (select s.number, s.day, min(s.n) as n, sum(s.goods + s.services) as missing from sold s where s.state = 'between'
                           group by s.sold_at, s.number, s.day having sum(s.goods + s.services) <> 0) b) end
$n$);
end;
$patch$;

select public.set_deskilo_schema_version(1564);
