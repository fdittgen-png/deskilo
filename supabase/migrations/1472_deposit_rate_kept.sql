-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a final invoice that was refused is made; an app of the last release shows the two new lines with their words)
--
-- A sale with a deposit is invoiced at its end also after a change of its VAT rate.
--
--   * In France and the United Kingdom what was paid in advance keeps the rate it was paid with, and the rest of the sale
--     takes the rate of the final invoice's day. The sold lines stay whole at the rate of the day; beside them stands, for
--     each part paid in advance at another rate, a pair of lines: `rate_off`, below zero, takes the part out of today's
--     rate, and `rate_paid` states the same part at the rate it was paid with. The deposit is then taken off as before.
--   * The country's rule is a row of the tax reference. Without one the invoice is refused as before.

-- ── 1. where a deposit keeps its rate ──
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'FR', 'quote_deposit_rate_kept', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'What was paid in advance keeps the VAT rate it was paid with, and the rest of the sale takes the rate of its day: VAT on an advance falls due when it is received (Directive 2006/112/EC, art. 65 and 93; ACTU-2022-00148 for goods), and the final invoice shows the split (BOI-TVA-LIQ-50 of 21/07/2014, 80)', false),
('issuing_gate', 'GB', 'quote_deposit_rate_kept', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'What was paid in advance keeps the VAT rate it was paid with, because a payment or an invoice before the supply is a supply of its own on that day (VAT Act 1994, s. 6(4)); the choice of s. 88(2) is not offered', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Whether what was paid in advance keeps the VAT rate it was paid with, in the country of the business on its day. A country
-- where the new rate applies to the whole sale has no such row: its final invoice needs a correction of the deposit instead.
create function public.deposit_rate_kept(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.workspaces w
                     join public.tax_reference t
                       on t.domain = 'issuing_gate' and t.key = 'quote_deposit_rate_kept'
                      and t.country = upper(btrim(coalesce(w.country_code, '')))
                      and t.valid_from <= public.workspace_today(w.id)
                      and (t.valid_to is null or t.valid_to > public.workspace_today(w.id))
                    where w.id = p_workspace_id
                    order by t.valid_from desc limit 1), false)
$fn$;

-- Whether a rate had this percentage on that day. On the day of a change it had both: the deposit may have been asked in the
-- morning and the new rate entered at noon.
create function public.vat_rate_had(p_rate_id uuid, p_day date, p_percent numeric)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce(public.vat_rate_percent_at(p_rate_id, p_day) = p_percent, false)
      or exists (select 1 from public.vat_rate_family(p_rate_id) f
                  where f.active and f.percent = p_percent and f.valid_from <= p_day and (f.valid_to is null or f.valid_to >= p_day))
$fn$;

-- The words of the two lines, in the language of the document.
create function public.deposit_rate_label(p_role text, p_day date, p_percent numeric, p_lang text)
returns text language sql immutable set search_path = public as $fn$
  select replace(replace(coalesce(w.words -> lower(left(coalesce(btrim(p_lang), 'en'), 2)), w.words -> 'en') ->> p_role,
           '{day}', to_char(p_day, case when lower(left(coalesce(btrim(p_lang), 'en'), 2)) = 'de' then 'DD.MM.YYYY' else 'DD/MM/YYYY' end)),
           '{percent}', case when lower(left(coalesce(btrim(p_lang), 'en'), 2)) in ('de', 'es', 'fr', 'it')
                             then replace(trim_scale(p_percent)::text, '.', ',') else trim_scale(p_percent)::text end)
    from (select '{"en": {"rate_off": "Part paid in advance on {day}, at today''s rate", "rate_paid": "Part paid in advance on {day}, at {percent}% VAT"},
                   "de": {"rate_off": "Am {day} vorausbezahlter Teil, zum heutigen Steuersatz", "rate_paid": "Am {day} vorausbezahlter Teil, mit {percent} % USt."},
                   "es": {"rate_off": "Parte pagada por anticipado el {day}, al tipo de hoy", "rate_paid": "Parte pagada por anticipado el {day}, con el {percent} % de IVA"},
                   "fr": {"rate_off": "Part payée d''avance le {day}, au taux du jour", "rate_paid": "Part payée d''avance le {day}, à {percent} % de TVA"},
                   "it": {"rate_off": "Parte pagata in anticipo il {day}, all''aliquota di oggi", "rate_paid": "Parte pagata in anticipo il {day}, con IVA al {percent} %"}}'::jsonb as words) w
$fn$;

-- ── 2. the pair ──
-- The lines that keep the rate of what was paid in advance, for the final invoice of [p_draft]: [p_lines] are its sold lines at
-- the rate of the day, [p_deducted] the lines that take its deposits off. '[]' where no rate changed since a deposit, or where
-- the country has no rule for it (the group of the old rate then falls below zero, and the invoice is refused); null when more
-- was paid in advance than the sold lines hold.
create function public.deposit_rate_pairs(p_draft public.standalone_invoice_drafts, p_lines jsonb, p_deducted jsonb, p_currency text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_day date := least(p_draft.service_date, public.workspace_today(p_draft.workspace_id));
  v_digits int := public.currency_minor_digits(p_currency);
  v_sold jsonb[];        -- the sold lines, together where they share rate, kind and basis
  v_net bigint[];        -- what each of them still has: net, gross, and which part of it is not paid in advance
  v_gross bigint[];
  v_left numeric[];
  v_deposits jsonb;
  v_d jsonb;
  v_worth bigint[];      -- the gross of each at the rate the deposit was paid with
  v_share bigint[];
  v_open int[];
  v_full int[];
  v_same boolean;
  v_rest bigint;
  v_all numeric;
  v_part record;
  v_paid_net bigint;
  v_before bigint;
  v_cum bigint;
  v_off_net bigint;
  v_off_gross bigint;
  v_paid_on date;
  v_line jsonb;
  v_pairs jsonb := '[]'::jsonb;
  i int;
begin
  select * into v_ws from public.workspaces where id = p_draft.workspace_id;
  select array_agg(to_jsonb(g) order by g.first) into v_sold from (
    select min(s.o) as first, s.rate, s.fixed, s.kind, s.basis, s.percent, s.category, sum(s.net) as net, sum(s.gross) as gross, jsonb_agg(s.net) as nets
      from (select x.o, nullif(x.l #>> '{commercial,reservation_charge_id}', '') is not null as fixed,
                   coalesce((select nullif(d ->> 'vat_rate_id', '')::uuid from jsonb_array_elements(p_draft.lines) d
                              where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1), public.workspace_default_vat_rate_id(p_draft.workspace_id)) as rate,
                   case when x.l #>> '{commercial,supply}' = 'goods' or x.l #>> '{commercial,charge,with}' = 'goods' then 'goods' else 'service' end as kind,
                   x.l #>> '{commercial,unit_price,basis}' as basis, (x.l ->> 'vat_percent')::numeric as percent, x.l ->> 'vat_category' as category,
                   (x.l #>> '{commercial,amounts,net_minor}')::bigint as net, (x.l #>> '{commercial,amounts,gross_minor}')::bigint as gross
              from jsonb_array_elements(p_lines) with ordinality x (l, o)) s
     group by s.rate, s.fixed, s.kind, s.basis, s.percent, s.category) g;
  -- Which sold lines each deposit was for: those whose own rate had its percentage on its day. Two rates that happen to have the
  -- same percentage today are not one. The deposit that fits the fewest lines chooses first.
  select jsonb_agg(to_jsonb(d) order by cardinality(d.fits), d.day desc, d.o) into v_deposits from (
    select x.o, x.l, x.percent, x.kind, x.day, x.net, x.gross, f.fits, f.changed
      from (select e.o, e.l, (e.l ->> 'vat_percent')::numeric as percent, e.l ->> 'vat_category' as category, coalesce(e.l #>> '{commercial,deposit,for}', 'service') as kind,
                   (e.l #>> '{commercial,tax_facts,tax_point}')::date as day, -(e.l #>> '{commercial,amounts,net_minor}')::bigint as net,
                   -(e.l #>> '{commercial,amounts,gross_minor}')::bigint as gross
              from jsonb_array_elements(p_deducted) with ordinality e (l, o)) x
     cross join lateral (
       select array_agg(b.no::int order by b.no) as fits, bool_or((b.s ->> 'percent')::numeric <> x.percent) as changed
         from unnest(v_sold) with ordinality b (s, no)
        where case when (b.s ->> 'fixed')::boolean then (b.s ->> 'percent')::numeric = x.percent
                   else public.vat_rate_had((b.s ->> 'rate')::uuid, x.day, x.percent) end
          -- a line without VAT because of who buys or where is no matter of a rate
          and b.s ->> 'category' = case when (b.s ->> 'percent')::numeric > 0 then 'S' else public.vat_zero_category(v_ws.id, coalesce(v_ws.vat_regime, 'not_subject'), v_day) end
          and x.category = case when x.percent > 0 then 'S' else public.vat_zero_category(v_ws.id, coalesce(v_ws.vat_regime, 'not_subject'), x.day) end) f
     where x.gross > 0 and f.fits is not null) d;
  if not exists (select 1 from jsonb_array_elements(v_deposits) d where (d ->> 'changed')::boolean) or not public.deposit_rate_kept(v_ws.id) then
    return '[]'::jsonb;
  end if;

  select array_agg((s ->> 'net')::bigint order by no), array_agg((s ->> 'gross')::bigint order by no), array_agg(1::numeric order by no)
    into v_net, v_gross, v_left from unnest(v_sold) with ordinality b (s, no);
  for v_d in select d from jsonb_array_elements(v_deposits) d loop
    -- a price without VAT is worth at the old rate what the order said: each line with its own rounding
    select array_agg(case when s ->> 'basis' = 'gross' then (s ->> 'gross')::bigint
                          else (select sum(n::bigint + round(n::bigint * (v_d ->> 'percent')::numeric / 100))::bigint from jsonb_array_elements_text(s -> 'nets') n) end order by no)
      into v_worth from unnest(v_sold) with ordinality b (s, no);
    v_share := array_fill(0::bigint, array[cardinality(v_sold)]);
    v_rest := (v_d ->> 'gross')::bigint;
    -- first the lines of the kind the deposit was for; the others only for what those no longer hold after an amendment
    foreach v_same in array array[true, false] loop
      select coalesce(array_agg(f::int), '{}') into v_open from jsonb_array_elements_text(v_d -> 'fits') f
       where ((v_sold[f::int] ->> 'kind') = (v_d ->> 'kind')) = v_same and round(v_left[f::int] * v_worth[f::int]) > 0;
      while v_rest > 0 and cardinality(v_open) > 0 loop
        select sum(v_worth[f]) into v_all from unnest(v_open) f;
        -- a line that would give more than it has gives what it has, and the rest is shared again
        select coalesce(array_agg(f), '{}') into v_full from unnest(v_open) f where v_rest * v_worth[f] / v_all > round(v_left[f] * v_worth[f]);
        if cardinality(v_full) > 0 then
          foreach i in array v_full loop
            v_share[i] := round(v_left[i] * v_worth[i])::bigint;
            v_rest := v_rest - v_share[i];
            v_open := array_remove(v_open, i);
          end loop;
          continue;
        end if;
        for v_part in
          select s.f, s.units + case when s.rank <= v_rest - sum(s.units) over () then 1 else 0 end as cents
            from (select f, div(v_rest * v_worth[f], v_all) as units, row_number() over (order by mod(v_rest * v_worth[f], v_all) desc, f) as rank
                    from unnest(v_open) f) s loop
          v_share[v_part.f] := v_part.cents::bigint;
        end loop;
        v_rest := 0;
      end loop;
    end loop;
    if v_rest > 0 then return null; end if;

    select coalesce((select max((m.matched_at at time zone coalesce(v_ws.timezone, 'UTC'))::date) from public.invoice_matches m
                      join public.customer_quote_deposits q on q.invoice_id = m.invoice_id and q.payment_ledger_id is null
                     where m.invoice_id = (v_d #>> '{l,commercial,deposit,invoice_id}')::uuid and m.status = 'confirmed'), (v_d ->> 'day')::date) into v_paid_on;
    v_cum := 0;
    v_before := 0;
    for i in 1 .. cardinality(v_sold) loop
      continue when v_share[i] = 0;
      -- the net of the deposit over its shares, so that together they are the deposit's own
      v_cum := v_cum + v_share[i];
      v_paid_net := round((v_d ->> 'net')::numeric * v_cum / (v_d ->> 'gross')::numeric)::bigint - v_before;
      v_before := v_before + v_paid_net;
      v_left[i] := v_left[i] - v_share[i]::numeric / v_worth[i];
      if round(v_left[i] * v_worth[i]) <= 0 then
        -- paid whole: exactly what is left goes, so nothing remains of a cent
        v_off_net := v_net[i];
        v_off_gross := v_gross[i];
      elsif v_sold[i] ->> 'basis' = 'gross' or (v_sold[i] ->> 'percent')::numeric = (v_d ->> 'percent')::numeric then
        v_off_gross := least(v_share[i], v_gross[i]);
        v_off_net := least(round(v_off_gross * 100 / (100 + (v_sold[i] ->> 'percent')::numeric))::bigint, v_net[i]);
      else
        v_off_net := least(v_paid_net, v_net[i]);
        v_off_gross := least(v_off_net + round(v_off_net * (v_sold[i] ->> 'percent')::numeric / 100)::bigint, v_gross[i]);
      end if;
      v_net[i] := v_net[i] - v_off_net;
      v_gross[i] := v_gross[i] - v_off_gross;
      -- a rate that did not change needs no pair: the deposit is taken off beside its line
      continue when (v_sold[i] ->> 'percent')::numeric = (v_d ->> 'percent')::numeric;
      for v_part in
        select r.role, r.net, r.gross, r.percent, r.category, r.day, r.kind from (values
          ('rate_off', -v_off_net, -v_off_gross, (v_sold[i] ->> 'percent')::numeric, v_sold[i] ->> 'category', v_day, v_sold[i] ->> 'kind'),
          ('rate_paid', v_paid_net, v_share[i], (v_d ->> 'percent')::numeric, v_d #>> '{l,vat_category}', (v_d ->> 'day')::date, v_d ->> 'kind')) r (role, net, gross, percent, category, day, kind) loop
        v_line := v_d -> 'l';
        v_pairs := v_pairs || jsonb_build_array(v_line || jsonb_build_object(
          'label', public.deposit_rate_label(v_part.role, v_paid_on, v_part.percent, nullif(v_ws.default_locale, '')),
          'amount_cents', v_part.gross, 'vat_percent', v_part.percent, 'vat_category', v_part.category,
          'commercial', (v_line -> 'commercial') || jsonb_build_object(
            'line_id', md5('deposit_' || v_part.role || ':' || p_draft.id::text || ':' || (v_line #>> '{commercial,line_id}') || ':' || i)::uuid,
            'unit_price', (v_line #> '{commercial,unit_price}') || jsonb_build_object('basis', v_sold[i] ->> 'basis',
              'amount', trim_scale(case when v_sold[i] ->> 'basis' = 'gross' then v_part.gross else v_part.net end::numeric / power(10::numeric, v_digits))::text),
            'tax_facts', (v_line #> '{commercial,tax_facts}') || jsonb_build_object('tax_point', v_part.day::text, 'category', v_part.category, 'vat_percent', v_part.percent),
            'amounts', (v_line #> '{commercial,amounts}') || jsonb_build_object(
              'net_minor', v_part.net::text, 'tax_minor', (v_part.gross - v_part.net)::text, 'gross_minor', v_part.gross::text),
            'deposit', (v_line #> '{commercial,deposit}') || jsonb_build_object('role', v_part.role, 'for', v_part.kind))));
      end loop;
    end loop;
  end loop;
  return v_pairs;
end
$fn$;
revoke execute on function public.deposit_rate_kept(uuid) from public, anon, authenticated;
revoke execute on function public.vat_rate_had(uuid, date, numeric) from public, anon, authenticated;
revoke execute on function public.deposit_rate_label(text, date, numeric, text) from public, anon, authenticated;
revoke execute on function public.deposit_rate_pairs(public.standalone_invoice_drafts, jsonb, jsonb, text) from public, anon, authenticated;

-- ── 3. the final invoice ──
-- replaces `p_old` where it stands exactly once, else null
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with [p_old] replaced by [p_new]; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text := pg_temp.anchor_replace(pg_get_functiondef(p_function::regprocedure), p_old, p_new);
begin
  if v is null then raise exception '%: its anchor is not there exactly once', p_function using errcode = 'DK409'; end if;
  execute v;
end
$fn$;

select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$  v_count int := 0;
$a$, $a$  v_count int := 0;
  v_pairs jsonb;
$a$);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$  if p_lines is not null and exists ($a$,
  $a$  if p_lines is not null and v_count > 0 then
    v_pairs := public.deposit_rate_pairs(p_draft, p_lines, v_lines, p_currency);
    if v_pairs is null then return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb; end if;
    v_lines := v_pairs || v_lines;
  end if;
  if p_lines is not null and exists ($a$);

-- Whether a refused final invoice is refused because the rate changed since the deposit. Where a deposit keeps its rate that is
-- left only for a deposit invoice whose percentage was not in force on its own day: a new rate entered late, for a day before it.
-- restates 1471
create or replace function public.deposit_rate_changed(p_draft public.standalone_invoice_drafts, p_preview jsonb)
returns boolean language sql stable security definer set search_path = public as $fn$
  with line as (
    select r.id, public.vat_rate_percent_at(r.id, least(p_draft.service_date, public.workspace_today(p_draft.workspace_id))) as percent
      from jsonb_array_elements(p_draft.lines) l
     cross join lateral (select coalesce(nullif(l ->> 'vat_rate_id', '')::uuid, public.workspace_default_vat_rate_id(p_draft.workspace_id)) as id) r)
  select coalesce(p_preview -> 'missing' ? 'deposit_exceeds', false) and exists (
    select 1
      from public.order_deposits_standing(p_draft.origin_order_id, coalesce(p_draft.origin_quote_id,
             (select o.origin_quote_id from public.customer_orders o where o.id = p_draft.origin_order_id))) d
      join public.invoices i on i.id = d.invoice_id
     cross join lateral jsonb_array_elements(i.lines) t
     where not exists (select 1 from line x where x.percent = (t ->> 'vat_percent')::numeric)
       and exists (select 1 from line x cross join lateral public.vat_rate_family(x.id) f where f.percent = (t ->> 'vat_percent')::numeric)
       and not (public.deposit_rate_kept(p_draft.workspace_id) and exists (
             select 1 from line x where public.vat_rate_had(x.id, (t #>> '{commercial,tax_facts,tax_point}')::date, (t ->> 'vat_percent')::numeric))))
$fn$;

-- ── 4. who reads the lines of an invoice ──
-- The VAT of the pair falls due with the sale it restates: at the delivery for goods.
create or replace function public.invoice_line_due_at_delivery(p_line jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(case when p_line #>> '{commercial,deposit,role}' = 'asked' then false
                    when p_line #>> '{commercial,deposit,role}' in ('deducted', 'rate_off', 'rate_paid') then p_line #>> '{commercial,deposit,for}' = 'goods'
                    else p_line #>> '{commercial,supply}' = 'goods'
                      -- a delivery charge that is part of the price of the goods beside it
                      or coalesce(p_line #>> '{commercial,charge,with}' = 'goods', false) end, false)
$fn$;

-- What is left of a deposit is compared with the line that takes it off alone: the pair names the deposit too, and with a price
-- without VAT its two lines do not cancel out, so the credit note could no longer be marked void.
select pg_temp.patch('public.credit_note_kept_by(public.invoices)', $a$            where l #>> '{commercial,deposit,invoice_id}' = v_deposit.id::text) then$a$,
  $a$            where l #>> '{commercial,deposit,invoice_id}' = v_deposit.id::text and l #>> '{commercial,deposit,role}' = 'deducted') then$a$);

-- Whether a credit note of an invoice that takes a deposit off lacks a line of the deposit: what is left of a rate would fall
-- below zero, or the lines of one deposit would come back in part. Where a deposit kept its rate its pair and its deduction are
-- one statement: one without the other would leave the part paid in advance twice, or nowhere.
create or replace function public.credit_note_lacks_deposit_line(p_invoice public.invoices, p_lines jsonb)
returns boolean language sql stable security definer set search_path = public as $fn$
  with given as (
    select l from jsonb_array_elements(p_lines) l
    union all
    select l from public.invoices n cross join lateral jsonb_array_elements(n.lines) l
     where n.workspace_id = p_invoice.workspace_id and n.credit_of_invoice_id = p_invoice.id and n.voided_at is null)
  select exists (select 1 from jsonb_array_elements(p_invoice.lines) l where l #>> '{commercial,deposit,role}' = 'deducted')
     and ((select sum((l #>> '{commercial,amounts,gross_minor}')::bigint) from jsonb_array_elements(p_lines) l) > 0
          or exists (
            select 1 from (select l from jsonb_array_elements(p_invoice.lines) l union all select l from given) x
             group by (x.l ->> 'vat_percent')::numeric, x.l ->> 'vat_category'
            having sum((x.l #>> '{commercial,amounts,gross_minor}')::bigint) < 0
                or sum((x.l #>> '{commercial,amounts,net_minor}')::bigint) < 0)
          or exists (
            select 1 from jsonb_array_elements(p_invoice.lines) o (line)
             cross join lateral (select coalesce(sum((g.l #>> '{commercial,quantity}')::numeric), 0) as quantity from given g
                                  where g.l #>> '{commercial,credits_line_id}' = o.line #>> '{commercial,line_id}') b
             where o.line #>> '{commercial,deposit,invoice_id}' is not null
             group by o.line #>> '{commercial,deposit,invoice_id}'
            having bool_or(o.line #>> '{commercial,deposit,role}' = 'rate_off') and min(b.quantity) <> max(b.quantity)))
$fn$;

revoke execute on function public.deposit_rate_changed(public.standalone_invoice_drafts, jsonb) from public, anon;
revoke execute on function public.invoice_line_due_at_delivery(jsonb) from public, anon;
revoke execute on function public.credit_note_lacks_deposit_line(public.invoices, jsonb) from public, anon;

select public.set_deskilo_schema_version(1472);
