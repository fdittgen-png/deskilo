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
--     The rate has to have been in force when the VAT of the deposit fell due: where it waits for the money, a deposit that
--     was asked before the change and paid after it is refused as before.
--   * A later deposit is shared over what each VAT rate of the sale still has, also after a change of a rate.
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
           '{percent}', case when lower(left(coalesce(btrim(p_lang), 'en'), 2)) <> 'en' and w.words ? lower(left(coalesce(btrim(p_lang), 'en'), 2))
                             then replace(trim_scale(p_percent)::text, '.', ',') else trim_scale(p_percent)::text end)
    from (select '{"en": {"rate_off": "Part paid in advance on {day}, at today''s rate", "rate_paid": "Part paid in advance on {day}, at {percent}% VAT"},
                   "de": {"rate_off": "Am {day} vorausbezahlter Teil, zum heutigen Steuersatz", "rate_paid": "Am {day} vorausbezahlter Teil, mit {percent} % USt."},
                   "es": {"rate_off": "Parte pagada por anticipado el {day}, al tipo de hoy", "rate_paid": "Parte pagada por anticipado el {day}, con el {percent} % de IVA"},
                   "fr": {"rate_off": "Part payée d''avance le {day}, au taux du jour", "rate_paid": "Part payée d''avance le {day}, à {percent} % de TVA"},
                   "it": {"rate_off": "Parte pagata in anticipo il {day}, all''aliquota di oggi", "rate_paid": "Parte pagata in anticipo il {day}, con IVA al {percent} %"}}'::jsonb as words) w
$fn$;

-- ── 2. which lines a deposit was for ──
-- The VAT rate a line of a draft is invoiced at: the one it names, for goods without one the rate of the item, else the default.
create function public.draft_line_rate_id(p_workspace_id uuid, p_line jsonb)
returns uuid language sql stable security definer set search_path = public as $fn$
  select coalesce(nullif(p_line ->> 'vat_rate_id', '')::uuid,
           case when p_line ->> 'supply' = 'goods' then (
             select coalesce(s.vat_rate_id, public.item_rate_in_force(p_workspace_id, s.id, 'vat_rate_id')) from public.services s
              where s.workspace_id = p_workspace_id and s.id::text = p_line ->> 'item_id') end,
           public.workspace_default_vat_rate_id(p_workspace_id))
$fn$;

-- How deposits are shared over the parts of a sale, for the final invoice and for the next deposit alike. [p_parts] are the
-- lines that share a rate: rate, fixed (a price that keeps its percentage), kind, basis, category, percent, gross and the nets
-- of its lines; [p_deposits] have percent, category, for, day and gross_minor. A deposit belongs to the parts whose own rate had
-- its percentage on its day: two rates that happen to have the same percentage today are not one. The deposit that fits the
-- fewest parts chooses first. Answers each deposit that fits one, in that order: "o" its place, "changed" whether a part has
-- another percentage now, "shares" what each part gives, "worth" what each part is at the deposit's rate, "left" which fraction
-- of each part is then not paid in advance, and "rest" what no part had room for.
create function public.deposit_shares(p_workspace_id uuid, p_day date, p_parts jsonb, p_deposits jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_regime text;
  v_parts jsonb[];
  v_left numeric[];
  v_worth bigint[];
  v_share bigint[];
  v_open int[];
  v_full int[];
  v_same boolean;
  v_rest bigint;
  v_all numeric;
  v_part record;
  v_d record;
  v_out jsonb := '[]'::jsonb;
  i int;
begin
  select coalesce(w.vat_regime, 'not_subject') into v_regime from public.workspaces w where w.id = p_workspace_id;
  select array_agg(p order by no), array_agg(1::numeric order by no) into v_parts, v_left from jsonb_array_elements(p_parts) with ordinality b (p, no);
  for v_d in
    select x.*, f.fits, f.changed
      from (select e.o, (e.d ->> 'percent')::numeric as percent, e.d ->> 'category' as category, e.d ->> 'for' as kind,
                   (e.d ->> 'day')::date as day, (e.d ->> 'gross_minor')::bigint as gross
              from jsonb_array_elements(p_deposits) with ordinality e (d, o)) x
     cross join lateral (
       select coalesce(array_agg(y.no order by y.no) filter (where y.had), array_agg(y.no order by y.no) filter (where y.said)) as fits,
              coalesce(bool_or(y.percent <> x.percent) filter (where y.had), false) as changed
         from (select b.no::int as no, (b.p ->> 'percent')::numeric as percent,
                      case when (b.p ->> 'fixed')::boolean then (b.p ->> 'percent')::numeric = x.percent
                           else public.vat_rate_had((b.p ->> 'rate')::uuid, x.day, x.percent) end as had,
                      -- a percentage that was agreed, for a rate entered late: no better match is known
                      coalesce((b.p ->> 'agreed')::boolean, false) and (b.p ->> 'percent')::numeric = x.percent as said
                 from unnest(v_parts) with ordinality b (p, no)
                -- a line without VAT because of who buys or where is no matter of a rate
                where b.p ->> 'category' = case when (b.p ->> 'percent')::numeric > 0 then 'S' else public.vat_zero_category(p_workspace_id, v_regime, p_day) end
                  and x.category = case when x.percent > 0 then 'S' else public.vat_zero_category(p_workspace_id, v_regime, x.day) end) y) f
     where x.gross > 0 and f.fits is not null
     order by cardinality(f.fits), x.day desc, x.o
  loop
    -- a price without VAT is worth at the old rate what the order said: each line with its own rounding
    select array_agg(case when p ->> 'basis' = 'gross' then (p ->> 'gross')::bigint
                          else (select sum(n::bigint + round(n::bigint * v_d.percent / 100))::bigint from jsonb_array_elements_text(p -> 'nets') n) end order by no)
      into v_worth from unnest(v_parts) with ordinality b (p, no);
    v_share := array_fill(0::bigint, array[cardinality(v_parts)]);
    v_rest := v_d.gross;
    -- first the lines of the kind the deposit was for; the others only for what those no longer hold after an amendment
    foreach v_same in array array[true, false] loop
      select coalesce(array_agg(f), '{}') into v_open from unnest(v_d.fits) f
       where ((v_parts[f] ->> 'kind') = v_d.kind) = v_same and round(v_left[f] * v_worth[f]) > 0;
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
    for i in 1 .. cardinality(v_parts) loop
      if v_share[i] <> 0 then v_left[i] := v_left[i] - v_share[i]::numeric / v_worth[i]; end if;
    end loop;
    v_out := v_out || jsonb_build_array(jsonb_build_object('o', v_d.o, 'changed', v_d.changed, 'fits', to_jsonb(v_d.fits),
               'shares', to_jsonb(v_share), 'worth', to_jsonb(v_worth), 'left', to_jsonb(v_left), 'rest', v_rest));
  end loop;
  return v_out;
end
$fn$;

-- Whether money of the deposit invoice [p_invoice_id], which states [p_percent] since [p_day], came in when the rate had another
-- percentage and the VAT waits for the money, by the rule the VAT return dates it with: its VAT then fell due at the new rate
-- (Directive 2006/112/EC, art. 65 and 93). Where the invoice itself is a tax point its rate stands; cash accounting moves the day
-- the VAT is declared, not the rate.
create function public.deposit_paid_at_another_rate(p_invoice_id uuid, p_rate_id uuid, p_day date, p_percent numeric)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.invoices i
      join public.workspaces w on w.id = i.workspace_id
     cross join lateral public.vat_tax_point_policy(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code)) p
     cross join lateral (
       select coalesce(le.occurred_on, (m.matched_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day
         from (select x.matched_at, x.payment_ledger_id from public.invoice_match_payments x where x.invoice_id = i.id
               union all
               select y.matched_at, y.payment_ledger_id from public.invoice_matches y
                where y.invoice_id = i.id and not exists (select 1 from public.invoice_match_payments x where x.invoice_id = i.id)) m
         left join public.ledger_entries le on le.id = m.payment_ledger_id) paid
     where i.id = p_invoice_id and p.standard = 'receipt' and coalesce(i.legal_snapshot ->> 'vat_exigibility', 'payment') <> 'invoice'
       and paid.day > p_day and public.vat_rate_percent_at(p_rate_id, paid.day) <> p_percent)
$fn$;

-- ── 3. the pair ──
-- The lines that keep the rate of what was paid in advance, for the final invoice of [p_draft]: [p_lines] are its sold lines at
-- the rate of the day, [p_deducted] the lines that take its deposits off. '[]' where no rate changed since a deposit, or where
-- the country has no rule for it (the group of the old rate then falls below zero, and the invoice is refused); null when more
-- was paid in advance than the sold lines hold, or when a deposit was paid at another rate than its invoice states.
create function public.deposit_rate_pairs(p_draft public.standalone_invoice_drafts, p_lines jsonb, p_deducted jsonb, p_currency text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_day date := least(p_draft.service_date, public.workspace_today(p_draft.workspace_id));
  v_digits int := public.currency_minor_digits(p_currency);
  v_sold jsonb[];        -- the sold lines, together where they share rate, kind and basis
  v_net bigint[];        -- what each of them still has: net and gross
  v_gross bigint[];
  v_deposits jsonb;
  v_shares jsonb;
  v_d jsonb;
  v_s jsonb;             -- how the deposit is shared over them
  v_share bigint;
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
                   (select public.draft_line_rate_id(p_draft.workspace_id, coalesce((
                      select d from jsonb_array_elements(p_draft.lines) d where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1), '{}'::jsonb))) as rate,
                   case when x.l #>> '{commercial,supply}' = 'goods' or x.l #>> '{commercial,charge,with}' = 'goods' then 'goods' else 'service' end as kind,
                   x.l #>> '{commercial,unit_price,basis}' as basis, (x.l ->> 'vat_percent')::numeric as percent, x.l ->> 'vat_category' as category,
                   (x.l #>> '{commercial,amounts,net_minor}')::bigint as net, (x.l #>> '{commercial,amounts,gross_minor}')::bigint as gross
              from jsonb_array_elements(p_lines) with ordinality x (l, o)) s
     group by s.rate, s.fixed, s.kind, s.basis, s.percent, s.category) g;
  select jsonb_agg(jsonb_build_object('l', e.l, 'percent', e.l -> 'vat_percent', 'category', e.l -> 'vat_category', 'for', coalesce(e.l #>> '{commercial,deposit,for}', 'service'),
                     'day', e.l #> '{commercial,tax_facts,tax_point}', 'net', -(e.l #>> '{commercial,amounts,net_minor}')::bigint,
                     'gross_minor', -(e.l #>> '{commercial,amounts,gross_minor}')::bigint) order by e.o) into v_deposits
    from jsonb_array_elements(p_deducted) with ordinality e (l, o);
  v_shares := public.deposit_shares(v_ws.id, v_day, to_jsonb(v_sold), v_deposits);
  if not exists (select 1 from jsonb_array_elements(v_shares) s where (s ->> 'changed')::boolean) or not public.deposit_rate_kept(v_ws.id) then
    return '[]'::jsonb;
  end if;

  select array_agg((s ->> 'net')::bigint order by no), array_agg((s ->> 'gross')::bigint order by no)
    into v_net, v_gross from unnest(v_sold) with ordinality b (s, no);
  for v_s in select s from jsonb_array_elements(v_shares) s loop
    v_d := v_deposits -> ((v_s ->> 'o')::int - 1);
    if (v_s ->> 'rest')::bigint > 0 then return null; end if;
    if (v_s ->> 'changed')::boolean and exists (
         select 1 from jsonb_array_elements_text(v_s -> 'fits') f
          where (v_sold[f::int] ->> 'percent')::numeric <> (v_d ->> 'percent')::numeric
            and public.deposit_paid_at_another_rate((v_d #>> '{l,commercial,deposit,invoice_id}')::uuid, (v_sold[f::int] ->> 'rate')::uuid,
                                                    (v_d ->> 'day')::date, (v_d ->> 'percent')::numeric)) then
      return null;
    end if;

    select coalesce((select max((m.matched_at at time zone coalesce(v_ws.timezone, 'UTC'))::date) from public.invoice_matches m
                      join public.customer_quote_deposits q on q.invoice_id = m.invoice_id and q.payment_ledger_id is null
                     where m.invoice_id = (v_d #>> '{l,commercial,deposit,invoice_id}')::uuid and m.status = 'confirmed'), (v_d ->> 'day')::date) into v_paid_on;
    v_cum := 0;
    v_before := 0;
    for i in 1 .. cardinality(v_sold) loop
      v_share := (v_s -> 'shares' ->> (i - 1))::bigint;
      continue when v_share = 0;
      -- the net of the deposit over its shares, so that together they are the deposit's own
      v_cum := v_cum + v_share;
      v_paid_net := round((v_d ->> 'net')::numeric * v_cum / (v_d ->> 'gross_minor')::numeric)::bigint - v_before;
      v_before := v_before + v_paid_net;
      if round((v_s -> 'left' ->> (i - 1))::numeric * (v_s -> 'worth' ->> (i - 1))::numeric) <= 0 then
        -- paid whole: exactly what is left goes, so nothing remains of a cent
        v_off_net := v_net[i];
        v_off_gross := v_gross[i];
      elsif v_sold[i] ->> 'basis' = 'gross' or (v_sold[i] ->> 'percent')::numeric = (v_d ->> 'percent')::numeric then
        v_off_gross := least(v_share, v_gross[i]);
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
          ('rate_paid', v_paid_net, v_share, (v_d ->> 'percent')::numeric, v_d ->> 'category', (v_d ->> 'day')::date, v_d ->> 'for')) r (role, net, gross, percent, category, day, kind) loop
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
-- ── 4. the next deposit ──
-- What the deposits of a sale took, with the day each one's rate is of: a later change of the rate does not make it another's.
-- restates 1467
create or replace function public.order_deposits_taken(p_order_id uuid, p_quote_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('percent', x.percent, 'category', x.category, 'for', x.kind, 'day', x.day, 'gross_minor', x.gross)
                            order by x.day, x.percent, x.category, x.kind), '[]'::jsonb)
    from (select (l ->> 'vat_percent')::numeric as percent, coalesce(l ->> 'vat_category', '') as category,
                 coalesce(l #>> '{commercial,deposit,for}', 'service') as kind, l #>> '{commercial,tax_facts,tax_point}' as day,
                 sum((l ->> 'amount_cents')::bigint + coalesce((
                   select sum((c ->> 'amount_cents')::bigint) from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
                    where n.workspace_id = i.workspace_id and n.credit_of_invoice_id = i.id and n.voided_at is null
                      and c #>> '{commercial,credits_line_id}' = l #>> '{commercial,line_id}'), 0))::bigint as gross
            from public.order_deposits_standing(p_order_id, p_quote_id) d
            join public.invoices i on i.id = d.invoice_id
           cross join lateral jsonb_array_elements(i.lines) l group by 1, 2, 3, 4) x
$fn$;

-- A deposit of [p_amount] over what each VAT rate of the sale still has, as quote_deposit_split_left shares it. Where a rate
-- changed since the sale was agreed, the lines are told apart by the percentage of today too, because the deposit is invoiced at
-- it, and what was taken before is found by the rate it was taken at. The answer keeps the percentages that were agreed.
create function public.deposit_split(p_workspace_id uuid, p_frozen_lines jsonb, p_draft_lines jsonb, p_amount bigint, p_taken jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_day date := public.workspace_today(p_workspace_id);
  v_lines jsonb;
  v_parts jsonb;
  v_left jsonb;
  v_taken jsonb;
  -- goods that name no rate are invoiced at the one of their item, and so is their deposit
  v_draft jsonb := (select jsonb_agg(case when d ->> 'supply' = 'goods' and nullif(d ->> 'vat_rate_id', '') is null
                                          then d || jsonb_build_object('vat_rate_id', public.draft_line_rate_id(p_workspace_id, d)) else d end order by o)
                      from jsonb_array_elements(p_draft_lines) with ordinality t (d, o));
begin
  select jsonb_agg(jsonb_build_object('l', x.l, 'rate', r.id, 'percent', x.percent, 'category', x.category,
           'kind', case when x.l #>> '{commercial,supply}' = 'goods' or public.invoice_charge_fact(r.d, v_draft) #>> '{charge,with}' = 'goods' then 'goods' else 'service' end,
           -- a line that is without VAT for another reason than its rate has no percentage of today
           'today', case when exists (select 1 from public.vat_rate_family(r.id) f where f.percent = x.percent)
                         then coalesce(public.vat_rate_percent_at(r.id, v_day), x.percent) else x.percent end) order by x.o)
    into v_lines
    from (select e.o, e.l, (e.l ->> 'vat_percent')::numeric as percent, coalesce(e.l ->> 'vat_category', '') as category
            from jsonb_array_elements(p_frozen_lines) with ordinality e (l, o)) x
   cross join lateral (
     select d.d, public.draft_line_rate_id(p_workspace_id, coalesce(d.d, '{}'::jsonb)) as id
       from (select (select d from jsonb_array_elements(v_draft) d where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1) as d) d) r;
  if not exists (select 1 from jsonb_array_elements(v_lines) l where (l ->> 'today')::numeric <> (l ->> 'percent')::numeric) then
    return public.quote_deposit_split_left(p_frozen_lines, v_draft, p_amount, p_taken);
  end if;

  select jsonb_agg(to_jsonb(g) order by g.first) into v_parts from (
    select min(o) as first, l ->> 'rate' as rate, l ->> 'kind' as kind, l #>> '{l,commercial,unit_price,basis}' as basis, (l ->> 'percent')::numeric as percent,
           l ->> 'category' as category, (l ->> 'today')::numeric as today, true as agreed, nullif(l #>> '{l,commercial,reservation_charge_id}', '') is not null as fixed,
           sum((l #>> '{l,commercial,amounts,gross_minor}')::bigint) as gross, jsonb_agg((l #>> '{l,commercial,amounts,net_minor}')::bigint) as nets
      from jsonb_array_elements(v_lines) with ordinality t (l, o) group by 2, 3, 4, 5, 6, 7, 9) g;
  v_left := public.deposit_shares(p_workspace_id, v_day, v_parts, p_taken) -> -1 -> 'left';
  select jsonb_agg(jsonb_build_object('percent', p -> 'percent', 'category', (p ->> 'category') || ' ' || (p ->> 'today'), 'for', p -> 'kind',
           'gross_minor', (p ->> 'gross')::bigint - round((p ->> 'gross')::numeric * coalesce((v_left ->> (no - 1)::int)::numeric, 1))::bigint))
    into v_taken from jsonb_array_elements(v_parts) with ordinality t (p, no);
  select jsonb_agg((l -> 'l') || jsonb_build_object('vat_category', (l ->> 'category') || ' ' || (l ->> 'today')) order by o)
    into v_lines from jsonb_array_elements(v_lines) with ordinality t (l, o);
  return (select coalesce(jsonb_agg(s || jsonb_build_object('category', split_part(s ->> 'category', ' ', 1)) order by o), '[]'::jsonb)
            from jsonb_array_elements(public.quote_deposit_split_left(v_lines, v_draft, p_amount, v_taken)) with ordinality t (s, o));
end
$fn$;
revoke execute on function public.deposit_rate_kept(uuid) from public, anon, authenticated;
revoke execute on function public.vat_rate_had(uuid, date, numeric) from public, anon, authenticated;
revoke execute on function public.draft_line_rate_id(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.deposit_shares(uuid, date, jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.deposit_paid_at_another_rate(uuid, uuid, date, numeric) from public, anon, authenticated;
revoke execute on function public.order_deposits_taken(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.deposit_split(uuid, jsonb, jsonb, bigint, jsonb) from public, anon, authenticated;
revoke execute on function public.deposit_rate_label(text, date, numeric, text) from public, anon, authenticated;
revoke execute on function public.deposit_rate_pairs(public.standalone_invoice_drafts, jsonb, jsonb, text) from public, anon, authenticated;

-- ── 5. the final invoice ──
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

select pg_temp.patch('public.order_deposit_draft_lines(public.customer_orders,uuid,numeric,bigint)', 'public.quote_deposit_split_left(', 'public.deposit_split(p_order.workspace_id, ');
select pg_temp.patch('public.quote_deposit_draft_lines(public.customer_quotes,uuid,numeric,bigint)', 'public.quote_deposit_split_left(', 'public.deposit_split(p_quote.workspace_id, ');

-- Whether a refused final invoice is refused because the rate changed since the deposit. Where a deposit keeps its rate that is
-- left for a deposit invoice whose percentage was not in force on its own day, a new rate entered late, and for one that was paid
-- when the rate had changed and whose VAT waited for the money.
-- restates 1471
create or replace function public.deposit_rate_changed(p_draft public.standalone_invoice_drafts, p_preview jsonb)
returns boolean language sql stable security definer set search_path = public as $fn$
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
$fn$;

-- ── 6. who reads the lines of an invoice ──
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
