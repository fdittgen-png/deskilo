-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a prepared return of a business in Germany, France, Switzerland, the United Kingdom or Italy states work on buildings abroad as O and a
--  service abroad under the category its box takes, which the app of the last release puts in the right box; goods to a business in another
--  member state (K), the reverse charge at home and a German sale at 0 % have names that app shows in no box, where it had the first two
--  in the box of services inside the Union by mistake. Spain and every other country get the same rows as before)
--
-- Germany, France, Switzerland, the United Kingdom and Italy: each sale without VAT stands in the box its form names, as in Spain. The
-- categories are chosen so that every row already stored keeps its box. The boxes, and what they were read from on 28 Dec 2026:
--   * Germany, UStVA: 43 exported goods, 41 goods and 21 services to a business in another member state, 45 every other sale whose place is
--     abroad, 60 the customer at home owes the VAT, 48 exempt, 87 taxed at 0 %.
--     https://www.elster.de/eportal/helpGlobal?themaGlobal=help_ustva_2019 and ...help_ustva_2026 (sales at 0 %). It names no buildings and
--     no customers outside the Union for 45: that is read from its general definition.
--   * France, CA3: E1 goods that leave the Union, F2 goods to a taxable person inside it, E2 the other sales without VAT, work on buildings
--     abroad and the reverse charge at home with them.
--     https://www.impots.gouv.fr/sites/default/files/formulaires/3310-ca3-sd/2026/3310-ca3-sd_5426.pdf, frame A
--   * Switzerland, MWST: 220 exported goods, 221 every sale whose place is abroad, 230 exempt; 200 is the turnover of all of them. The
--     seller's side of a reverse charge at home is not settled by the text and stays in 221.
--     https://www.gate.estv.admin.ch/mwst-webpublikationen/public/pages/displayDocs/cipherPrinterFriendly.xhtml?componentId=1028053&publicationId=1013189&language=de
--     (MWST-Info 15, 1.3) and MWST-Info 06 part II, 3: work on a building is done where the building stands
--   * United Kingdom, box 6 includes supplies outside the scope of the VAT there.
--     https://www.gov.uk/guidance/how-to-fill-in-and-submit-your-vat-return-vat-notice-70012, 3.7
--   * Italy, VP2 includes sales outside the territory that need an invoice (articles 7 to 7-septies): instructions of the Comunicazione
--     liquidazioni periodiche IVA, Agenzia delle Entrate.
-- Canada stays as it is: its guide RC4022 says two things about line 101 for sales outside Canada.
-- A return already filed stays as it is, and the next one does not correct it for the new names alone (vat_return_lines).

-- What the return of a country calls the kinds of sales without VAT, no row where it does not tell them apart; the twin of
-- VatUntaxedKindNames in the app, where the form stands. The names of exported goods, of a service outside the Union, of goods to a business
-- in another country, of a sale at home the customer owes the VAT for, and of a line that is itself at 0 %.
create function public.vat_untaxed_kind_names(p_country text)
returns table (goods_out text, service_out text, goods_union text, at_home text, zero text)
language sql immutable set search_path = public
as $fn$
  select k.goods_out, k.service_out, k.goods_union, k.at_home, k.zero
    from (values ('ES', 'Z', 'G', 'AE', 'domestic_reverse', 'Z'),
                 ('DE', 'Z', 'G', 'K',  'domestic_reverse', 'domestic_zero'),
                 ('FR', 'G', 'O', 'K',  'domestic_reverse', 'Z'),
                 ('CH', 'G', 'O', 'AE', 'AE',               'Z'),
                 ('GB', 'G', 'G', 'AE', 'AE',               'Z'),
                 ('IT', 'G', 'G', 'AE', 'AE',               'Z')) k(country, goods_out, service_out, goods_union, at_home, zero)
   where k.country = upper(btrim(coalesce(p_country, '')))
$fn$;
revoke execute on function public.vat_untaxed_kind_names(text) from public, anon, authenticated;

-- Whether the return of a country tells the kinds of sales without VAT apart; by the same table.
create or replace function public.vat_return_states_apart(p_country text) returns boolean language sql immutable set search_path = public
as $fn$
  select exists (select 1 from public.vat_untaxed_kind_names(p_country))
$fn$;
revoke execute on function public.vat_return_states_apart(text) from public, anon, authenticated;

-- The category in which the return of a business in p_seller_country states a line sold without VAT, '' for a line without one; the twin of
-- VatUntaxedKinds in the app. Work on a building abroad is O everywhere. Goods without a country of the customer count as sold at home:
-- nothing says that they left. A country that tells nothing apart, or none, keeps the category of the line. It takes the place of the
-- function that knew the Spanish names alone.
drop function public.vat_return_untaxed_category(jsonb, text);
create function public.vat_return_untaxed_category(p_line jsonb, p_buyer_country text, p_seller_country text default '')
returns text language sql immutable set search_path = public
as $fn$
  select case
           when public.invoice_line_abroad(p_line) then 'O'
           when k.zero is null then x.category
           when x.category = 'G' and x.goods then k.goods_out
           when x.category = 'G' then k.service_out
           when x.category = 'AE' and (x.buyer = x.seller or (x.buyer = '' and x.goods)) then k.at_home
           when x.category = 'AE' and x.goods then k.goods_union
           when x.category = 'Z' then k.zero
           else x.category
         end
    from (select coalesce(p_line ->> 'vat_category', '') as category, upper(btrim(coalesce(p_buyer_country, ''))) as buyer,
                 upper(btrim(coalesce(p_seller_country, ''))) as seller,
                 coalesce(p_line #>> '{commercial,supply}' = 'goods', false)
                   or coalesce(p_line #>> '{commercial,deposit,for}' = 'goods', false) as goods) x
    left join public.vat_untaxed_kind_names(p_seller_country) k on true
$fn$;
revoke execute on function public.vat_return_untaxed_category(jsonb, text, text) from public, anon, authenticated;

-- The kinds are now told apart in a document whose goods fall due with their delivery too: the goods on their day, the rest with the money.
-- restates 1453: 25 of 449 lines change
CREATE OR REPLACE FUNCTION public.vat_return_parts(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(invoice_id uuid, tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint, at_delivery boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
declare
  v_tz text;
  v_country text;
  v_legal jsonb;
  v_zero text;
  v_option text;
  v_ws_rule text;
  v_ws_backstop text;
  v_rule text;
  v_backstop text;
  v_policy record;
  inv record;
  ins record;
  v_rates numeric[];
  v_abroad boolean[]; -- whether the group is work on buildings abroad, which stands in no box
  v_cats text[];
  v_gross bigint[];
  v_net bigint[];
  v_total bigint;
  v_mag bigint;
  v_issued date;
  v_pay_on date[];
  v_pay_cents bigint[];
  v_want_on date[];
  v_want_cents bigint[];
  v_on date[];
  v_cents bigint[];
  v_left bigint;
  v_take bigint;
  v_stop date;
  v_day date;
  v_month text[];
  v_widest int;
  v_received bigint;
  v_complete boolean;
  v_cum bigint[];
  v_prev_g bigint[];
  v_prev_n bigint[];
  v_placed bigint;
  v_target bigint;
  v_cnet bigint;
  v_g bigint;
  v_n bigint;
  v_frozen text;
  v_rest bigint; -- the document without its goods
  due record;
  i int;
  k int;
  v_apart boolean; -- whether the return asks for the kinds of sales without VAT apart
  v_kinds text[]; -- those kinds in the document, the group each is cut out of (its place in v_rates), and their amounts
  v_kind_at int[];
  v_kind_gross bigint[];
  v_kind_net bigint[];
  v_kind_cum bigint[];
  v_kind_prev_g bigint[];
  v_kind_prev_n bigint[];
  v_wide int;
  j int;
  v_goods_day date; -- the day of goods that name none
  v_credit boolean; -- whether the document is a credit note, whose goods are due when it is issued
begin
  select coalesce(nullif(w.timezone, ''), 'UTC'),
         upper(btrim(coalesce(w.country_code, ''))),
         coalesce(w.invoice_legal, '{}'::jsonb),
         case w.vat_regime when 'vat_registered' then 'S'
                           when 'exempt' then 'E' else 'O' end
    into v_tz, v_country, v_legal, v_zero
    from public.workspaces w where w.id = p_workspace_id;
  if not found then return; end if;
  v_apart := public.vat_return_states_apart(v_country);
  -- InvoiceLegal.fromJson: the stored option, else the #896 key.
  v_option := case
    when v_legal ->> 'vat_tax_point' in ('standard', 'invoice', 'cash')
      then v_legal ->> 'vat_tax_point'
    when v_legal ->> 'vat_exigibility' = 'invoice' then 'invoice'
    when v_legal ->> 'vat_exigibility' = 'payment' then 'cash'
  end;
  select b.rule, b.backstop into v_ws_rule, v_ws_backstop
    from public.vat_tax_point_basis(v_country, v_option) b;

  for inv in
    with shares as materialized (
      -- each invoice's part of every payment of its grouping, credits included; never what was paid above the total
      select h.payer_id, h.invoice_id, array_agg(h.paid_at order by h."position") as pay_at, array_agg(h.cents order by h."position") as pay_cents
        from public.invoice_payment_shares(p_workspace_id) h where h.grouped and h.cents > 0 group by 1, 2
    ), settled as (
      -- allocateSettlementPayment: a confirmed settlement payment pays
      -- its sources in the snapshot's order, each up to what it owes.
      select s.id as sid, s.issued_at as s_issued, m.matched_at, e.n,
             nullif(e.v ->> 'invoice_id', '')::uuid as src,
             coalesce((e.v ->> 'total_cents')::numeric::bigint, 0) as owed,
             m.paid_cents
        from public.invoices s
        join public.invoice_matches m on m.invoice_id = s.id
             and m.status <> 'pending'
        cross join lateral jsonb_array_elements(
             case when jsonb_typeof(s.settles) = 'array' then s.settles
                  else '[]'::jsonb end) with ordinality e(v, n)
       where s.workspace_id = p_workspace_id and s.kind = 'settlement'
         and s.voided_at is null
    ), allocated as (
      select st.*,
             least(st.owed, st.paid_cents - coalesce(sum(greatest(st.owed, 0))
               over (partition by st.sid order by st.n
                     rows between unbounded preceding and 1 preceding), 0)) as take
        from settled st
    ), alloc as (
      -- The oldest settlement wins a source two of them name, as the
      -- view's newest-first walk leaves it.
      select distinct on (a.src) a.src, a.take, a.matched_at, a.sid
        from allocated a
       where a.src is not null and a.owed > 0 and a.take > 0
       order by a.src, a.s_issued asc, a.sid desc
    )
    select i.id, i.issued_at, i.period, i.lines, i.total_cents,
           case when jsonb_typeof(i.vat_totals) = 'array' then i.vat_totals
                else '[]'::jsonb end as vat_totals,
           i.legal_snapshot, i.credit_of_invoice_id, coalesce(i.parties #>> '{buyer,country}', '') as buyer_country,
           coalesce(al.take, m.paid_cents) as paid,
           coalesce(al.matched_at, m.matched_at) as matched_at,
           shares.pay_at, shares.pay_cents,
           (al.src is not null or (m.id is not null and m.status <> 'pending'))
             as has_payment
      from public.invoices i
      left join public.invoice_matches m on m.invoice_id = i.id
      left join alloc al on al.src = i.id
      left join shares on shares.payer_id = al.sid and shares.invoice_id = al.src
     where i.workspace_id = p_workspace_id
       and i.kind <> 'settlement'
       and i.voided_at is null
     order by i.issued_at, i.id
  loop
    -- Gross and per-line net per rate, the rates highest first.
    select array_agg(x.r order by x.r desc, x.a), array_agg(x.g order by x.r desc, x.a),
           array_agg(x.n order by x.r desc, x.a), array_agg(x.a order by x.r desc, x.a)
      into v_rates, v_gross, v_net, v_abroad
      from (select coalesce((l ->> 'vat_percent')::numeric, 0) as r, public.invoice_line_abroad(l) as a,
                   sum((l ->> 'amount_cents')::numeric::bigint)::bigint as g,
                   sum(public.invoice_line_net_cents(l))::bigint as n
              from jsonb_array_elements(
                     case when jsonb_typeof(inv.lines) = 'array' then inv.lines
                          else '[]'::jsonb end) l
             group by 1, 2) x;
    continue when v_rates is null;
    v_cats := '{}';
    for k in 1 .. array_length(v_rates, 1) loop
      v_cats := array_append(v_cats, case when v_abroad[k] then 'abroad' else coalesce(
        (select t ->> 'category' from jsonb_array_elements(inv.vat_totals) t
          where (t ->> 'percent')::numeric = v_rates[k] and coalesce(t ->> 'category', '') <> ''
            -- beside work abroad the total of the same rate may be that work's own: only a category of the other lines counts
            and (not true = any (v_abroad) or exists (
                  select 1 from jsonb_array_elements(inv.lines) l
                   where l ->> 'vat_category' = t ->> 'category' and coalesce((l ->> 'vat_percent')::numeric, 0) = v_rates[k]
                     and not public.invoice_line_abroad(l))) limit 1),
        case when v_rates[k] > 0 then 'S' else v_zero end) end);
    end loop;
    -- The kinds of what is sold without VAT. They are cut out of a group after the money is spread over the groups, so a
    -- group comes to the same amount with them and without them.
    v_kinds := '{}';
    if v_apart then
      select coalesce(array_agg(x.c order by x.g, x.c collate "C"), '{}'), array_agg(x.g order by x.g, x.c collate "C"),
             array_agg(x.gross order by x.g, x.c collate "C"), array_agg(x.net order by x.g, x.c collate "C")
        into v_kinds, v_kind_at, v_kind_gross, v_kind_net
        from (select r.g, coalesce(nullif(public.vat_return_untaxed_category(l, inv.buyer_country, v_country), ''), v_cats[r.g]) as c,
                     sum((l ->> 'amount_cents')::numeric::bigint)::bigint as gross, sum(public.invoice_line_net_cents(l))::bigint as net
                from generate_subscripts(v_rates, 1) r(g)
                join lateral jsonb_array_elements(inv.lines) l
                  on coalesce((l ->> 'vat_percent')::numeric, 0) = v_rates[r.g] and public.invoice_line_abroad(l) = v_abroad[r.g]
               where v_rates[r.g] = 0
               group by 1, 2) x;
      v_kind_prev_g := array_fill(0::bigint, array[cardinality(v_kinds)]);
      v_kind_prev_n := v_kind_prev_g;
    end if;

    v_total := 0;
    for k in 1 .. array_length(v_rates, 1) loop v_total := v_total + v_gross[k]; end loop;
    v_mag := abs(v_total);
    v_issued := (inv.issued_at at time zone v_tz)::date;
    v_rest := v_total;
    -- goods fall due whole on their day; what is left of each rate is dated below
    if inv.legal_snapshot ->> 'vat_exigibility_goods' = 'delivery' then
      v_credit := inv.total_cents < 0 or inv.credit_of_invoice_id is not null;
      -- Asked with no day of the invoice, the last day the goods name themselves is what comes back latest; goods without a day take it.
      select coalesce(nullif(max(g.due_on), '-infinity'), v_issued) into v_goods_day
        from public.vat_goods_due((select jsonb_agg(l) from jsonb_array_elements(inv.lines) l where not public.invoice_line_abroad(l)), '-infinity', false) g;
      for due in
        -- line by line, so that goods without VAT are told apart by their kind
        select g.due_on as d, g.percent as pct, x.c, sum(g.gross_cents)::bigint as gross, sum(g.net_cents)::bigint as net
          from (select l, case when v_apart and coalesce((l ->> 'vat_percent')::numeric, 0) = 0
                               then coalesce(nullif(public.vat_return_untaxed_category(l, inv.buyer_country, v_country), ''), v_cats[array_position(v_rates, 0::numeric)]) end as c
                  from jsonb_array_elements(inv.lines) l
                 -- materials of work abroad are part of that work, so they are dated with it
                 where not public.invoice_line_abroad(l)) x
         cross join lateral public.vat_goods_due(jsonb_build_array(x.l), case when v_credit then v_issued else v_goods_day end, v_credit) g
         group by 1, 2, 3 order by 1, 2 desc, x.c collate "C"
      loop
        k := array_position(v_rates, due.pct);
        v_gross[k] := v_gross[k] - due.gross;
        v_net[k] := v_net[k] - due.net;
        v_rest := v_rest - due.gross;
        -- what is left of the kind waits for the money
        for j in 1 .. cardinality(v_kinds) loop
          continue when due.c is null or v_kind_at[j] <> k or v_kinds[j] <> due.c;
          v_kind_gross[j] := v_kind_gross[j] - due.gross;
          v_kind_net[j] := v_kind_net[j] - due.net;
        end loop;
        continue when due.d < p_start or due.d > p_end or (due.gross = 0 and due.net = 0);
        invoice_id := inv.id;
        tax_point := due.d;
        percent := trim_scale(due.pct);
        category := coalesce(due.c, v_cats[k]);
        credit_note := inv.total_cents < 0;
        gross_cents := due.gross;
        net_cents := due.net;
        at_delivery := true;
        return next;
      end loop;
    end if;

    -- The basis the invoice froze (frozenTaxPointBasis): the printed
    -- exigibility wins over the workspace's current choice.
    v_rule := v_ws_rule;
    v_backstop := v_ws_backstop;
    v_frozen := inv.legal_snapshot ->> 'vat_exigibility';
    select * into v_policy
      from public.vat_tax_point_policy(coalesce(inv.legal_snapshot ->> 'seller_country', ''));
    if v_frozen = 'payment' and v_rule <> 'receipt' then
      v_rule := 'receipt';
      v_backstop := v_policy.cash_backstop;
    elsif v_frozen = 'invoice' and v_rule = 'receipt' then
      v_rule := case when v_policy.standard = 'receipt' then 'invoice'
                     else v_policy.standard end;
      v_backstop := 'none';
    end if;

    -- a deposit that was asked is dated by its money alone, its credit note by the refund: a cash rule's last day is counted
    -- from a supply, and there was none yet
    if exists (select 1 from jsonb_array_elements(inv.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
       and public.deposit_vat_on_receipt(coalesce(nullif(inv.legal_snapshot ->> 'seller_country', ''), v_country)) then
      v_rule := 'receipt';
      v_backstop := 'none';
    end if;

    -- paymentsOf: the instalments recorded one by one, capped at the
    -- confirmed aggregate; the aggregate alone when there are none.
    v_pay_on := '{}';
    v_pay_cents := '{}';
    if inv.has_payment then
      v_left := inv.paid;
      i := 0;
      for ins in
        select p.matched_at, p.amount_cents::bigint as cents
          from (select x.invoice_id, x.matched_at, x.amount_cents, x.id from public.invoice_match_payments x
                 where x.invoice_id = inv.id
                union all
                select r.invoice_id, r.paid_at, r.amount_cents, r.id from public.credit_note_refunds r
                 where r.invoice_id = inv.id and r.status = 'confirmed') p
         where p.invoice_id = inv.id
         order by p.matched_at, p.id
      loop
        i := i + 1;
        exit when v_left <= 0;
        v_take := least(ins.cents, v_left);
        if v_take > 0 then
          v_pay_on := v_pay_on || (ins.matched_at at time zone v_tz)::date;
          v_pay_cents := v_pay_cents || v_take;
        end if;
        v_left := v_left - v_take;
      end loop;
      if i = 0 and inv.paid > 0 then
        v_pay_on := array[(inv.matched_at at time zone v_tz)::date];
        v_pay_cents := array[inv.paid::bigint];
      end if;
      -- An invoice of a grouping has no payment of its own: its part of each payment of the grouping, on that day.
      if i = 0 and inv.pay_at is not null then
        select array_agg((u.at at time zone v_tz)::date order by u.o), array_agg(u.cents order by u.o)
          into v_pay_on, v_pay_cents
          from unnest(inv.pay_at, inv.pay_cents) with ordinality u(at, cents, o);
      end if;
      -- The payments in day order.
      select coalesce(array_agg(d order by d, o), '{}'),
             coalesce(array_agg(c order by d, o), '{}')
        into v_pay_on, v_pay_cents
        from unnest(v_pay_on, v_pay_cents) with ordinality u(d, c, o);
    end if;

    -- _portions: what each rule asks for, then put() over it.
    v_want_on := '{}';
    v_want_cents := '{}';   -- null = whatever is left
    if inv.total_cents < 0 and v_rule <> 'receipt' then
      v_rule := 'invoice';  -- a credit note is due when issued
    end if;
    if v_mag = 0 then
      v_on := array[v_issued];
      v_cents := array[0::bigint];
    else
      if v_rule = 'invoice' then
        v_want_on := array[v_issued];
        v_want_cents := array[null::bigint];
      elsif v_rule = 'receipt' then
        v_stop := null;
        if inv.total_cents >= 0 and v_backstop = 'end_of_following_year' then
          v_month := regexp_match(coalesce(inv.period, ''), '^(\d{4})-(\d{2})');
          v_day := case when v_month is not null
                         and v_month[2]::int between 1 and 12
                        then (make_date(v_month[1]::int, v_month[2]::int, 1)
                              + make_interval(months => 1) - make_interval(days => 1))::date
                        else v_issued end;
          v_stop := make_date(extract(year from v_day)::int + 1, 12, 31);
        elsif inv.total_cents >= 0 and v_backstop = 'one_year_after_issue' then
          v_stop := make_date(extract(year from v_issued)::int + 1,
                              extract(month from v_issued)::int, 1)
                    + (extract(day from v_issued)::int - 1);
        end if;
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          v_want_on := v_want_on || case when v_stop is not null and v_pay_on[k] > v_stop
                                          then v_stop else v_pay_on[k] end;
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        if v_stop is not null then
          v_want_on := v_want_on || v_stop;
          v_want_cents := v_want_cents || null::bigint;
        end if;
      elsif v_rule = 'service_period' then
        v_month := regexp_match(coalesce(inv.period, ''), '^(\d{4})-(\d{2})');
        v_stop := case when v_month is not null and v_month[2]::int between 1 and 12
                       then (make_date(v_month[1]::int, v_month[2]::int, 1)
                             + make_interval(months => 1) - make_interval(days => 1))::date
                       else v_issued end;
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          exit when v_pay_on[k] >= v_stop;
          v_want_on := v_want_on || v_pay_on[k];
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        v_want_on := v_want_on || v_stop;
        v_want_cents := v_want_cents || null::bigint;
      else -- earlier_of
        for k in 1 .. coalesce(array_length(v_pay_on, 1), 0) loop
          exit when v_pay_on[k] >= v_issued;
          v_want_on := v_want_on || v_pay_on[k];
          v_want_cents := v_want_cents || v_pay_cents[k];
        end loop;
        v_want_on := v_want_on || v_issued;
        v_want_cents := v_want_cents || null::bigint;
      end if;
      v_on := '{}';
      v_cents := '{}';
      v_left := v_mag;
      for k in 1 .. coalesce(array_length(v_want_on, 1), 0) loop
        v_take := case when v_want_cents[k] is null then v_left
                       else least(v_want_cents[k], v_left) end;
        continue when v_take <= 0;
        i := coalesce(array_length(v_on, 1), 0);
        if i > 0 and v_on[i] = v_want_on[k] then
          v_cents[i] := v_cents[i] + v_take;
        else
          v_on := v_on || v_want_on[k];
          v_cents := v_cents || v_take;
        end if;
        v_left := v_left - v_take;
      end loop;
    end if;

    -- _slices: each portion over the rates, cumulatively; the rounding
    -- remainder of a step goes to the widest rate.
    v_widest := 1;
    for k in 2 .. array_length(v_rates, 1) loop
      if abs(v_gross[k]) > abs(v_gross[v_widest]) then v_widest := k; end if;
    end loop;
    v_prev_g := array_fill(0::bigint, array[array_length(v_rates, 1)]);
    v_prev_n := v_prev_g;
    v_received := 0;
    for i in 1 .. coalesce(array_length(v_on, 1), 0) loop
      v_received := v_received + v_cents[i];
      v_complete := v_mag = 0 or v_received >= v_mag;
      if v_complete then
        v_cum := v_gross;
      else
        v_cum := v_gross;
        v_placed := 0;
        for k in 1 .. array_length(v_rates, 1) loop
          v_cum[k] := round(v_gross[k]::numeric * v_received / v_mag)::bigint;
          v_placed := v_placed + v_cum[k];
        end loop;
        v_target := round(v_rest::numeric * v_received / v_mag)::bigint;
        v_cum[v_widest] := v_cum[v_widest] + (v_target - v_placed);
      end if;
      for k in 1 .. array_length(v_rates, 1) loop
        v_cnet := case when v_complete then v_net[k]
                       else public.vat_split_net(v_cum[k], v_rates[k]) end;
        v_g := v_cum[k] - v_prev_g[k];
        v_n := v_cnet - v_prev_n[k];
        v_prev_g[k] := v_cum[k];
        v_prev_n[k] := v_cnet;
        if cardinality(v_kinds) > 0 and v_rates[k] = 0 then
          v_kind_cum := v_kind_gross;
          v_placed := 0;
          v_wide := null;
          for j in 1 .. cardinality(v_kinds) loop
            continue when v_kind_at[j] <> k;
            if not v_complete then v_kind_cum[j] := round(v_kind_gross[j]::numeric * v_received / v_mag)::bigint; end if;
            v_placed := v_placed + v_kind_cum[j];
            if v_wide is null or abs(v_kind_gross[j]) > abs(v_kind_gross[v_wide]) then v_wide := j; end if;
          end loop;
          -- the rounding goes to the widest kind
          if not v_complete then v_kind_cum[v_wide] := v_kind_cum[v_wide] + v_cum[k] - v_placed; end if;
          for j in 1 .. cardinality(v_kinds) loop
            continue when v_kind_at[j] <> k;
            v_cnet := case when v_complete then v_kind_net[j] else v_kind_cum[j] end;
            v_g := v_kind_cum[j] - v_kind_prev_g[j];
            v_n := v_cnet - v_kind_prev_n[j];
            v_kind_prev_g[j] := v_kind_cum[j];
            v_kind_prev_n[j] := v_cnet;
            continue when (v_g = 0 and v_n = 0) or v_on[i] < p_start or v_on[i] > p_end;
            invoice_id := inv.id;
            tax_point := v_on[i];
            percent := 0;
            category := v_kinds[j];
            credit_note := inv.total_cents < 0;
            gross_cents := v_g;
            net_cents := v_n;
            at_delivery := false;
            return next;
          end loop;
          continue;
        end if;
        continue when v_g = 0 and v_n = 0;
        continue when v_on[i] < p_start or v_on[i] > p_end;
        invoice_id := inv.id;
        tax_point := v_on[i];
        percent := trim_scale(v_rates[k]);
        category := v_cats[k];
        credit_note := inv.total_cents < 0;
        gross_cents := v_g;
        net_cents := v_n;
        at_delivery := false;
        return next;
      end loop;
    end loop;
  end loop;
end;
$function$;
revoke execute on function public.vat_return_parts(uuid, date, date) from public, anon, authenticated;

select public.set_deskilo_schema_version(1475);
