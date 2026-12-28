-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_rate_pairs(p_draft standalone_invoice_drafts, p_lines jsonb, p_deducted jsonb, p_currency text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
