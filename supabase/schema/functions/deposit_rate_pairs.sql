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
    if public.deposit_new_rate_whole(v_ws.id) and exists (select 1 from jsonb_array_elements(v_shares) s where (s ->> 'changed')::boolean) then
      if exists (select 1 from jsonb_array_elements(v_shares) s where (s ->> 'rest')::bigint > 0) then return null; end if;
      return jsonb_build_object('corrected', (select jsonb_agg(v_deposits -> ((s ->> 'o')::int - 1) #> '{l,commercial,line_id}')
                                                from jsonb_array_elements(v_shares) s where (s ->> 'changed')::boolean));
    end if;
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

    select coalesce((select a.completed_on from public.customer_quote_deposits q
                      cross join lateral public.invoice_paid_answer(q.invoice_id) a
                     where q.invoice_id = (v_d #>> '{l,commercial,deposit,invoice_id}')::uuid and q.payment_ledger_id is null and a.collected),
                    (select max((m.matched_at at time zone coalesce(v_ws.timezone, 'UTC'))::date) from public.invoice_matches m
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
          'label', public.deposit_rate_label(v_part.role, v_paid_on, v_part.percent, public.document_language_for(v_ws.id, p_draft.subject_member_id)),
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
