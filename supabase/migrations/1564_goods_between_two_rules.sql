-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (small_business_turnover_v1 says three things more where another day than that of the issue counts; an app of the last release does not read them)
--
-- The answer about the limit for small businesses names the goods that no year counts, and says whether the rule of the day is confirmed.
--
--   * Each year counts by its own rule. Where a rule that asks for the day of the invoice is followed by one that asks for the day the VAT falls
--     due, goods delivered before the turn and invoiced after it are in neither year. They stay out of both: only their invoice is named,
--     with the amount of these goods without VAT, and the sum of all of them.
--   * Where a rule turns is read from the reference data, for any country and year.
--   * Services of the same invoice count when they are paid, a credit note on its own day by both rules, so neither is named.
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
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.small_business_sold_when_paid(uuid,integer,text)'::regprocedure),
    $a$           upper(btrim(coalesce(w.country_code, ''))) as country,
$a$,
    $n$           upper(btrim(coalesce(w.country_code, ''))) as country,
           -- the rule the year before was counted by: that of its last day
           p_rule = 'tax_due' and public.small_business_day_rule(w.country_code, make_date(p_year - 1, 12, 31)) = 'issued' as turned,
$n$),
    $a$  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind,$a$,
    $n$  union all
  -- goods delivered before a year that has a new rule and invoiced in it: the old rule asked for the invoice, the new one asks for the delivery
  select d.issued_at, (d.issued_at at time zone ws.tz)::date, 'invoice', d.number, d.currency, false, sum(v.goods)::bigint, sum(v.net - v.goods)::bigint, sum(v.unsaid)::bigint,
         0::bigint, 0::bigint, 'between'
    from ws join delivered v on ws.turned and v.due_on < make_date(p_year, 1, 1)
    join docs d on d.id = v.id and d.currency = ws.currency and d.issued_at >= ws.since and d.issued_at < ws.until
   group by d.id, d.issued_at, d.number, d.currency, ws.tz having sum(v.net) <> 0
  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind,$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.small_business_turnover_of(uuid,integer)'::regprocedure),
    $a$                    from sold s where s.state = 'unpaid') end
$a$,
    $n$                    from sold s where s.state = 'unpaid')
              || (select jsonb_build_object(
                    'counts_on_confirmed', exists (select 1 from public.tax_reference t where t.domain = 'tax_point' and t.key = 'small_business' and t.country = ws.country
                                                     and t.valid_from <= ws.on_day and (t.valid_to is null or t.valid_to > ws.on_day) and t.confirmed),
                    'between_rules', coalesce(jsonb_agg(jsonb_build_object('number', s.number, 'day', s.day, 'amount_minor', s.goods + s.services) order by s.n), '[]'::jsonb),
                    'between_rules_minor', coalesce(sum(s.goods + s.services), 0))
                    from sold s where s.state = 'between') end
$n$);
end;
$patch$;

select public.set_deskilo_schema_version(1564);
