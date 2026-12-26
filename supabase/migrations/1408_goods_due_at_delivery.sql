-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- In France the VAT of goods sold falls due with their delivery, that of services when they are paid (#5458).
--   * The tax reference: a new version of the policy row of France says goods: delivery; the version before it is closed.
--     A country without the key has one rule for everything.
--   * An invoice freezes vat_exigibility_goods beside vat_exigibility where that row is in force and the tax waits for
--     the money. An invoice without it counts as before, and a credit note takes the key of the invoice it credits.
--   * The return dates the goods of such an invoice apart from the rest, and the books let the tax of each wait on its own.
-- No invoice that is issued and no return that is filed changes. An app of an earlier release reads what it read before.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old)
              then replace(p_def, p_old, p_new) end;
$fn$;

-- ── 1. the tax reference ──
do $patch$
declare
  v_def text := pg_get_functiondef('public.tax_reference_valid(text, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $a$array['standard', 'invoice_option', 'cash_option', 'cash_backstop']$a$,
    $a$array['standard', 'invoice_option', 'cash_option', 'cash_backstop', 'goods']$a$);
  v_def := pg_temp.anchor_replace(v_def,
    $a$ = any (array['none', 'end_of_following_year', 'one_year_after_issue']), false);$a$,
    $a$ = any (array['none', 'end_of_following_year', 'one_year_after_issue'])
         and (not p_value ? 'goods' or p_value -> 'goods' = '"delivery"'::jsonb), false);$a$);
  if v_def is null then raise exception 'tax_reference_valid is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- the version in force ends the day the next one begins
update public.tax_reference set valid_to = date '2026-12-26'
 where domain = 'tax_point' and country = 'FR' and key = 'policy' and valid_to is null and valid_from < date '2026-12-26';

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('exemption_text', 'FR', 'exigibility_receipts_services', '1900-01-01', '{"regime":"exigibility_receipts_services","text":"TVA sur les prestations de services acquittée sur les encaissements."}'::jsonb, 'CGI art. 269, 2, c, https://bofip.impots.gouv.fr/bofip/283-PGP.html, § 30, for an invoice that also holds goods (CGI art. 269, 2, a); not confirmed by a professional', false),
('tax_point', 'FR', 'policy', '2026-12-26', '{"standard":"receipt","invoice_option":true,"cash_option":false,"cash_backstop":"none","goods":"delivery"}'::jsonb, 'Goods at delivery, a deposit when it is received: CGI art. 269, 2, a, https://bofip.impots.gouv.fr/doctrine/pgp/534-PGP, § 1, 40, 65. Services when paid, unless the seller chose invoices: CGI art. 269, 2, c, https://bofip.impots.gouv.fr/bofip/283-PGP.html, § 30. Not confirmed by a professional', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- ── 2. what an invoice freezes ──
-- When the tax on goods sold on the day [p_on] falls due in [p_country]: 'delivery', or null where goods and services have one rule. Read
-- apart from vat_tax_point_policy, whose answer the buyer's side and released apps know by its four columns.
create function public.vat_goods_tax_point(p_country text, p_on date)
returns text language sql stable security definer set search_path = public as $fn$
  select x.v ->> 'goods'
    from (select t.value as v from public.tax_reference t
           where t.domain = 'tax_point' and t.key = 'policy'
             and t.country in (upper(btrim(coalesce(p_country, ''))), '*')
             and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
           order by (t.country = '*') limit 1) x
$fn$;
revoke execute on function public.vat_goods_tax_point(text, date) from public, anon, authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_legal_snapshot(uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $a$  return v_body || jsonb_build_object('fingerprint',$a$,
    $a$  -- goods fall due apart only where services wait for the money: a seller who chose invoices has one day for both
  if v_body ->> 'vat_exigibility' = 'payment' and public.vat_goods_tax_point(v_body ->> 'seller_country', public.workspace_today(p_workspace_id)) is not null then
    v_body := v_body || jsonb_build_object('vat_exigibility_goods', public.vat_goods_tax_point(v_body ->> 'seller_country', public.workspace_today(p_workspace_id)));
  end if;
  return v_body || jsonb_build_object('fingerprint',$a$);
  if v_def is null then raise exception 'invoice_legal_snapshot is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- The legal snapshot of [p_invoice] with the rule for goods of the invoice it credits. A credit note takes back tax that
-- fell due by that invoice's rule, whatever is in force on its own day, so it has that key, or none. Any other invoice
-- keeps its snapshot as it is.
create function public.invoice_legal_snapshot_credited(p_invoice public.invoices)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_goods text;
  v_body jsonb;
begin
  if p_invoice.credit_of_invoice_id is null then return p_invoice.legal_snapshot; end if;
  select i.legal_snapshot ->> 'vat_exigibility_goods' into v_goods
    from public.invoices i where i.id = p_invoice.credit_of_invoice_id and i.workspace_id = p_invoice.workspace_id;
  v_body := (p_invoice.legal_snapshot - 'fingerprint' - 'vat_exigibility_goods')
    || case when v_goods is null then '{}'::jsonb else jsonb_build_object('vat_exigibility_goods', v_goods) end;
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end
$fn$;
revoke execute on function public.invoice_legal_snapshot_credited(public.invoices) from public, anon, authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_legal_freeze()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$new.legal_snapshot := public.invoice_legal_snapshot_ruled(new);$a$,
    $a$new.legal_snapshot := public.invoice_legal_snapshot_credited(new); new.legal_snapshot := public.invoice_legal_snapshot_ruled(new);$a$);
  if v_def is null then raise exception 'invoice_legal_freeze is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- ── 3. the goods of an invoice, and their day ──
-- Whether the line [p_line] of an invoice that freezes a day for its goods falls due with their delivery. A deposit that
-- is asked is due when it is paid, whatever it is for; one that is taken off again follows what it was for. The return
-- and the books both ask here, so they cannot part.
create function public.invoice_line_due_at_delivery(p_line jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(case p_line #>> '{commercial,deposit,role}'
                    when 'asked' then false
                    when 'deducted' then p_line #>> '{commercial,deposit,for}' = 'goods'
                    else p_line #>> '{commercial,supply}' = 'goods' end, false)
$fn$;
revoke execute on function public.invoice_line_due_at_delivery(jsonb) from public, anon, authenticated;

-- The goods of the invoice lines [p_lines] per day and rate. A line has the day it froze. One that takes a deposit off
-- is a copy of the deposit's line with the deposit's day, so it takes the last day of the goods it is deducted from; so
-- does a line without a day, and [p_issued] stands in when no goods have one. A credit note is due when it is issued.
create function public.vat_goods_due(p_lines jsonb, p_issued date, p_credit boolean)
returns table (due_on date, percent numeric, gross_cents bigint, net_cents bigint)
language sql immutable set search_path = public as $fn$
  with goods as (
    select coalesce((l ->> 'vat_percent')::numeric, 0) as pct, (l ->> 'amount_cents')::numeric::bigint as gross,
           public.invoice_line_net_cents(l) as net,
           case when l #>> '{commercial,deposit,role}' is null
                then nullif(l #>> '{commercial,tax_facts,tax_point}', '')::date end as own_day
      from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) l
     where public.invoice_line_due_at_delivery(l)
  ), dated as (
    select case when p_credit then p_issued
                else coalesce(g.own_day, (select max(x.own_day) from goods x), p_issued) end as d, g.pct, g.gross, g.net
      from goods g
  )
  select d.d, d.pct, sum(d.gross)::bigint, sum(d.net)::bigint from dated d group by 1, 2 order by 1, 2 desc
$fn$;
revoke execute on function public.vat_goods_due(jsonb, date, boolean) from public, anon, authenticated;

-- ── 4. the return ──
-- vat_return_parts is the engine of the return with one more column, at_delivery: whether an amount is of goods that
-- fell due with their delivery. It is the installed vat_return_amounts with the goods of an invoice taken out before
-- the loop that dates by the money; that loop keeps the whole document as its measure, so 600 of 1,200 paid are half of
-- the services, whatever else the invoice holds.
do $patch$
declare
  v_def text := pg_get_functiondef('public.vat_return_amounts(uuid, date, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, 'FUNCTION public.vat_return_amounts(', 'FUNCTION public.vat_return_parts(');
  v_def := pg_temp.anchor_replace(v_def, 'gross_cents bigint, net_cents bigint)', 'gross_cents bigint, net_cents bigint, at_delivery boolean)');
  v_def := pg_temp.anchor_replace(v_def, '  v_frozen text;', $a$  v_frozen text;
  v_rest bigint; -- the document without its goods
  due record;$a$);
  v_def := pg_temp.anchor_replace(v_def, '           i.legal_snapshot,', '           i.legal_snapshot, i.credit_of_invoice_id,');
  v_def := pg_temp.anchor_replace(v_def, '    v_issued := (inv.issued_at at time zone v_tz)::date;',
    $a$    v_issued := (inv.issued_at at time zone v_tz)::date;
    v_rest := v_total;
    -- goods fall due whole on their day; what is left of each rate is dated below
    if inv.legal_snapshot ->> 'vat_exigibility_goods' = 'delivery' then
      for due in
        select g.due_on as d, g.percent as pct, g.gross_cents as gross, g.net_cents as net
          from public.vat_goods_due(inv.lines, v_issued, inv.total_cents < 0 or inv.credit_of_invoice_id is not null) g
      loop
        k := array_position(v_rates, due.pct);
        v_gross[k] := v_gross[k] - due.gross;
        v_net[k] := v_net[k] - due.net;
        v_rest := v_rest - due.gross;
        continue when due.d < p_start or due.d > p_end or (due.gross = 0 and due.net = 0);
        invoice_id := inv.id;
        tax_point := due.d;
        percent := trim_scale(due.pct);
        category := coalesce(
          (select t ->> 'category' from jsonb_array_elements(inv.vat_totals) t
            where (t ->> 'percent')::numeric = due.pct and coalesce(t ->> 'category', '') <> '' limit 1),
          case when due.pct > 0 then 'S' else v_zero end);
        credit_note := inv.total_cents < 0;
        gross_cents := due.gross;
        net_cents := due.net;
        at_delivery := true;
        return next;
      end loop;
    end if;$a$);
  v_def := pg_temp.anchor_replace(v_def, 'v_target := round(v_total::numeric * v_received / v_mag)::bigint;',
                                         'v_target := round(v_rest::numeric * v_received / v_mag)::bigint;');
  v_def := pg_temp.anchor_replace(v_def, '        net_cents := v_n;', $a$        net_cents := v_n;
        at_delivery := false;$a$);
  if v_def is null then raise exception 'vat_return_amounts is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.vat_return_parts(uuid, date, date) from public, anon, authenticated;

-- What a business owes per document, day, rate and category: the parts of vat_return_parts added up, in their order.
-- The return joins these rows with those it filed, so goods and services of one day are one row.
-- restates 1317
create or replace function public.vat_return_amounts(p_workspace_id uuid, p_start date, p_end date)
returns table (invoice_id uuid, tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
language sql stable security definer set search_path = public as $fn$
  select a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note, sum(a.gross_cents)::bigint, sum(a.net_cents)::bigint
    from public.vat_return_parts(p_workspace_id, p_start, p_end)
           with ordinality a (invoice_id, tax_point, percent, category, credit_note, gross_cents, net_cents, at_delivery, n)
   group by a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note
  having sum(a.gross_cents) <> 0 or sum(a.net_cents) <> 0
   order by min(a.n)
$fn$;
revoke execute on function public.vat_return_amounts(uuid, date, date) from public, anon;

-- ── 5. the books ──
-- The tax of the goods among [p_lines] that falls due with their delivery, at one rate and category: the part of a
-- line of vat_totals that does not wait for the money.
create function public.posting_delivery_vat(p_lines jsonb, p_percent numeric, p_category text)
returns bigint language sql immutable set search_path = public as $fn$
  select coalesce(sum((l ->> 'amount_cents')::bigint - public.invoice_line_net_cents(l)), 0)::bigint
    from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) l
   where public.invoice_line_due_at_delivery(l) and (l ->> 'vat_percent')::numeric = p_percent
     and coalesce(nullif(l ->> 'vat_category', ''), 'S') = coalesce(nullif(p_category, ''), 'S')
$fn$;
revoke execute on function public.posting_delivery_vat(jsonb, numeric, text) from public, anon, authenticated;

-- The revenue and tax lines of one rate of an invoice. [p_waits] says what of the invoice waits on vat_pending: 'goods',
-- 'rest', and 'split' where goods are dated apart at all; null when nothing waits. Only when one part waits and the
-- other does not are there two tax lines; every other invoice is booked as posting_sale_lines books it.
create function public.posting_sale_by_tax_point(p_issuer_site_id uuid, p_day date, p_group text, p_net bigint, p_vat bigint,
                                                 p_lines jsonb, p_percent numeric, p_category text, p_waits jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_sold jsonb := public.posting_goods_part(p_lines, p_percent, p_category);
  v_goods bigint := 0;
  v_goods_wait boolean := coalesce(p_waits ? 'goods', false);
  v_rest_waits boolean := coalesce(p_waits ? 'rest', false);
begin
  if p_waits ? 'split' and v_goods_wait <> v_rest_waits then
    v_goods := public.posting_delivery_vat(p_lines, p_percent, p_category);
    return public.posting_sale_lines(p_issuer_site_id, p_day, p_group, p_net, 0, 'vat_output', v_sold || '{"vat": 0}')
        || public.posting_line(p_issuer_site_id, 'vat_output', p_group, p_day, case when v_goods_wait then p_vat - v_goods else v_goods end, false)
        || public.posting_line(p_issuer_site_id, 'vat_pending', null, p_day, case when v_goods_wait then v_goods else p_vat - v_goods end, false);
  end if;
  return public.posting_sale_lines(p_issuer_site_id, p_day, p_group, p_net, p_vat,
                                   case when v_rest_waits then 'vat_pending' else 'vat_output' end, v_sold);
end
$fn$;
revoke execute on function public.posting_sale_by_tax_point(uuid, date, text, bigint, bigint, jsonb, numeric, text, jsonb) from public, anon, authenticated;

-- The entries of the books. v_deferred says per invoice which part of its tax waits, its goods or the rest, and each part
-- is booked, released and written off on its own.
-- restates 1334: 27 of 597 lines change
CREATE OR REPLACE FUNCTION public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  -- the entries, joined into one value at the end: adding each to one growing jsonb value takes time by their square
  v_postings jsonb[] := '{}';
  v_blockers jsonb := '{}'::jsonb;
  i record;
  m record;
  t record;
  v_lines jsonb;
  v_gross bigint;
  v_paid bigint;
  v_spent bigint;
  v_day date;
  v_rest bigint;
  v_left bigint;
  v_part bigint;
  v_tax bigint;
  v_n int;
  v_k int;
  d record;
  pl record;
  pay record;
  v_sign int;
  v_net bigint;
  v_rec bigint;
  v_grp text;
  v_default boolean;
  v_unqualified boolean;
  v_tz text;
  v_points jsonb;
  v_deferred jsonb; -- {invoice id: true}, the invoices whose tax waits
  v_waiting jsonb; -- {line id: true}, the bought services whose tax waits
  v_out jsonb; -- {purchase id: true}, the bills whose tax is not stated or does not follow from its rate
  v_new jsonb;
  v_wait bigint;
  rel record;
  v_space text;
  v_converted jsonb[];
  v_entry record;
  v_fx public.document_exchange_rates;
  -- the days of the periods closed while the books counted in UTC
  v_utc_days datemultirange;
  -- the days on which documents without a site have no issuer
  v_unissued datemultirange := '{}';
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  select s.country_code, s.is_default into v_country, v_default from public.sites s
   where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id;
  if not found then raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown'; end if;

  -- A document that names no site is the default site's. It has no issuer
  -- where the business has no default site, and in a period that was closed
  -- and exported while it had none. Such documents are computed as if this
  -- issuer answered for them, then taken out again and named (below), so
  -- the rules that find them are written once.
  if v_default then
    select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_unissued
      from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.issuer_missing and bp.reopened_at is null;
  elsif (public.default_site(p_workspace_id)).id is null then
    v_default := true;
    v_unissued := '{(,)}';
  end if;

  -- ── the tax points (0521) ─────────────────────────────────────────────
  -- The declaration's own engine (`vat_return_amounts`, 0402) dates the
  -- output tax of every invoice. Tax not exactly due on the invoice day
  -- waits on `vat_pending` and is released to `vat_output:<group>` on each
  -- tax point, as the FEC does it (`fec_writer.dart`).
  select coalesce(nullif(w.timezone, ''), 'UTC'), w.currency_code into v_tz, v_space
    from public.workspaces w where w.id = p_workspace_id;
  -- Reopened periods count too: their documents may not slip into a period
  -- closed since then.
  select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_utc_days
    from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.days_in_utc;
  select coalesce(jsonb_agg(jsonb_build_object('id', a.invoice_id, 'on', a.tax_point, 'percent', a.percent,
                                               'category', a.category, 'vat', a.gross_cents - a.net_cents, 'goods', a.at_delivery)), '[]'::jsonb)
    into v_points
    from public.vat_return_parts(p_workspace_id, '1900-01-01', '9999-12-31') a;
  with pts as (
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, (e ->> 'vat')::bigint as vat, (e ->> 'goods')::boolean as goods
      from jsonb_array_elements(v_points) e
  ), docs as (
    select inv.id, (inv.issued_at at time zone v_tz)::date as issued,
           coalesce((select sum((e ->> 'vat_cents')::bigint)
                       from jsonb_array_elements(coalesce(inv.vat_totals, '[]'::jsonb)) e), 0) as vat
      from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
  ), late as (
    select docs.id, coalesce(bool_or(pts.goods), false) as split,
           coalesce(bool_or(pts.goods and pts.vat <> 0 and pts.d <> docs.issued), false) as goods_wait,
           coalesce(bool_or(not pts.goods and pts.vat <> 0 and pts.d <> docs.issued), false)
             or coalesce(sum(pts.vat) filter (where not pts.goods and pts.d = docs.issued), 0)
                <> docs.vat - coalesce(sum(pts.vat) filter (where pts.goods), 0) as rest_waits
      from docs left join pts on pts.id = docs.id
     where docs.vat <> 0
     group by docs.id, docs.vat
  )
  select coalesce(jsonb_object_agg(late.id, case when late.split then '{"split": true}'::jsonb else '{}'::jsonb end
           || case when late.goods_wait then '{"goods": true}'::jsonb else '{}'::jsonb end
           || case when late.rest_waits then '{"rest": true}'::jsonb else '{}'::jsonb end), '{}'::jsonb)
    into v_deferred from late where late.goods_wait or late.rest_waits;

  -- ── the documents of the period ───────────────────────────────────────
  for i in
    select inv.* from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null
       and coalesce(inv.kind, '') <> 'settlement'
       and public.posting_day(inv.issued_at, v_tz, v_utc_days) between p_from and p_to
     order by inv.issued_at, inv.number
  loop
    v_day := public.posting_day(i.issued_at, v_tz, v_utc_days);
    v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                           from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) e), i.total_cents);
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then v_gross := i.total_cents; end if;
    select coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'payment'), 0),
           coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'expense'), 0)
      into v_paid, v_spent
      from jsonb_array_elements(coalesce(i.lines, '[]'::jsonb)) l
     where coalesce((l ->> 'vat_percent')::numeric, 0) = 0 and (l ->> 'amount_cents')::bigint < 0;
    if v_gross - v_paid - v_spent <> i.total_cents then
      v_blockers := v_blockers || jsonb_build_object('unbalanced:' || i.number,
        jsonb_build_object('block', 'unbalanced', 'subject', i.number));
      continue;
    end if;
    v_lines := public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_gross, true);
    for t in
      select (e ->> 'net_cents')::bigint as net, (e ->> 'vat_cents')::bigint as vat,
             (e ->> 'percent')::numeric as percent, coalesce(e ->> 'category', 'S') as category,
             nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                              coalesce(e ->> 'category', 'S'), v_day), '') as grp
        from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
       order by n
    loop
      v_lines := v_lines || public.posting_sale_by_tax_point(p_issuer_site_id, v_day, t.grp, t.net, t.vat,
        i.lines, t.percent, t.category, v_deferred -> i.id::text);
    end loop;
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, null, i.total_cents, 0, 'vat_output',
        public.posting_goods_part(i.lines, null, null));
    end if;
    v_postings := array_append(v_postings, public.posting_entry('sales',
      case when i.total_cents < 0 or i.credit_of_invoice_id is not null then 'credit_note' else 'invoice' end, v_day, i.id, i.number, i.currency, v_lines) -> 0);
    if v_paid <> 0 then
      v_postings := array_append(v_postings, public.posting_entry('bank', 'receipt', v_day, i.id, i.number, i.currency,
        public.posting_line(p_issuer_site_id, 'bank', null, v_day, v_paid, true)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_paid, false)) -> 0);
    end if;
    -- A netted expense credit (v_spent) books nothing here (0524): the
    -- member's receipt booked the expense against the member's account
    -- when it was approved, and the netting only settles that account.
  end loop;

  -- ── receipts and write-offs dated in the period ───────────────────────
  -- A settlement's payment is allocated to its sources, oldest first and to
  -- the cent (accounting_view.dart); the settlement itself books nothing.
  for m in
    with own as (
      -- A refunded credit note's match holds the amount paid OUT, positive
      -- (0436): it is money leaving the bank, signed as such.
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals,
             (case when x.resolution = 'refunded' and inv.total_cents < 0 and x.paid_cents > 0
                   then -x.paid_cents else x.paid_cents end)::bigint as paid,
             (case when x.resolution = 'refunded' and inv.total_cents < 0
                   then least(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                         where r.invoice_id = inv.id and r.status = 'confirmed'), 0) - abs(x.paid_cents), 0)
                   when inv.total_cents < 0 then x.paid_cents - public.invoice_paid_from_kept_credit_cents(inv.id)
                   else 0 end)::bigint as bank, -- its receipts are rows of their own, below
             x.writeoff_cents,
             x.matched_at, x.writeoff_at,
             public.provider_receipt_split(inv.id, x.payment_ledger_id, x.paid_cents) as clearing
        from public.invoices inv
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed'
       where inv.workspace_id = p_workspace_id
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), refunds as (
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, -r.amount_cents::bigint as paid,
             -r.amount_cents::bigint as bank, null::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, '[]'::jsonb as clearing,
             -- numbered as they were recorded, so a later part with an earlier day leaves the others their numbers
             row_number() over (partition by r.invoice_id order by r.created_datetime, r.id) as part,
             -- the movement of the bank that paid this part, not the one that paid another
             public.bank_refund_facts(p_workspace_id, r.invoice_id, r.id) as facts
        from public.credit_note_refunds r
        join public.invoices inv on inv.id = r.invoice_id
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed' and x.resolution = 'refunded'
       where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.way is distinct from 'credit'
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), alloc as (
      select src.id, src.number, src.currency, src.total_cents, src.vat_totals,
             greatest(least(src.total_cents::bigint,
                            x.paid_cents - coalesce(sum(s.total) over (
                              partition by st.id order by s.n rows between unbounded preceding and 1 preceding), 0)),
                      0)::bigint as paid,
             0::bigint as bank, null::bigint as writeoff_cents,
             x.matched_at, x.writeoff_at, '[]'::jsonb as clearing
        from public.invoices st
        join public.invoice_matches x on x.invoice_id = st.id and x.status = 'confirmed'
        cross join lateral (
          select (e ->> 'invoice_id')::uuid as invoice_id, (e ->> 'total_cents')::bigint as total, n
            from jsonb_array_elements(coalesce(st.settles, '[]'::jsonb)) with ordinality y(e, n)) s
        join public.invoices src on src.id = s.invoice_id
       where st.workspace_id = p_workspace_id and st.kind = 'settlement' and st.voided_at is null
    )
    , receipts as (
      -- one receipt per payment that moved money, on its day; a grouping's are spread over its invoices
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, r.cents as paid, r.cents as bank, 0::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, r.clearing, r.part, r.facts
        from public.invoice_receipts(p_workspace_id, p_from, p_to) r
        join public.invoices inv on inv.id = r.invoice_id
       where r.cents <> 0
         and (r.grouped or (inv.total_cents >= 0 and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))))
    )
    select own.*, 1::bigint as part, null::jsonb as facts from own union all select refunds.* from refunds union all select * from receipts
    union all select alloc.*, 1::bigint, null::jsonb from alloc where paid > 0
  loop
    v_day := public.posting_day(m.matched_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and m.bank <> 0 then
      v_new := public.posting_entry('bank',
        case when m.bank < 0 then 'refund' else 'receipt' end, v_day, m.id, m.number, m.currency,
        public.provider_clearing_lines(p_issuer_site_id, v_day, m.bank, m.clearing)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.bank, false));
      v_new := case when m.facts is null then public.posting_bank_entry(p_workspace_id, m.id, v_new) -> 0
                    else (v_new -> 0) || m.facts end;
      -- a further part says which one it is; every other entry stays as it was
      if m.part > 1 then v_new := v_new || jsonb_build_object('part', m.part); end if;
      v_postings := array_append(v_postings, v_new);
    end if;
    v_rest := coalesce(m.writeoff_cents, m.total_cents - m.paid);
    v_day := public.posting_day(m.writeoff_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and v_rest > 0 then
      v_lines := '[]'::jsonb;
      v_n := greatest(jsonb_array_length(coalesce(m.vat_totals, '[]'::jsonb)), 1);
      v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                             from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) e), 0);
      v_left := v_rest;
      v_k := 0;
      for t in
        select ((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint) as gross,
               (e ->> 'percent')::numeric as percent, coalesce(e ->> 'category', 'S') as category,
               (e ->> 'vat_cents')::bigint as vat,
               nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                                coalesce(e ->> 'category', 'S'), v_day), '') as grp
          from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
         order by n
      loop
        v_k := v_k + 1;
        v_part := case when v_k = v_n or v_gross = 0 then v_left else (v_rest * t.gross) / v_gross end;
        v_left := v_left - v_part;
        v_tax := case when t.gross = 0 then 0 else (v_part * t.vat) / t.gross end;
        -- what still waits is what no payment released; the tax of goods that fell due left vat_output instead
        v_wait := case
          when not coalesce(v_deferred -> m.id::text ? 'rest', false) then 0
          when not v_deferred -> m.id::text ? 'split' then v_tax
          else t.vat - public.posting_delivery_vat((select x.lines from public.invoices x where x.id = m.id), t.percent, t.category)
               - coalesce((select sum((e ->> 'vat')::bigint) from jsonb_array_elements(v_points) e
                            where e ->> 'id' = m.id::text and not (e ->> 'goods')::boolean
                              and (e ->> 'percent')::numeric = t.percent), 0) end;
        -- A deferred invoice's unpaid tax never left vat_pending (0526).
        v_lines := v_lines
          || public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_part - v_tax, true)
          || public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_wait, true)
          || public.posting_line(p_issuer_site_id, 'vat_output', t.grp, v_day, v_tax - v_wait, true);
      end loop;
      if v_k = 0 then
        v_lines := public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_rest, true);
      end if;
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_rest, false);
      v_postings := array_append(v_postings, public.posting_entry('other', 'write_off', v_day, m.id, m.number, m.currency, v_lines) -> 0);
    end if;
  end loop;

  -- ── a provider's fee and payout through its clearing account (0698) ──
  if v_default then
    v_postings := v_postings || array(select x.e from jsonb_array_elements(
      public.provider_settlement_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_country, v_tz, v_space))
      with ordinality x(e, n) order by x.n);
  end if;

  -- ── the output tax released on its tax points (0521) ──────────────────
  -- An entry of a further payment carries the number of that payment, counted as recorded, like the refunds above: a
  -- payment recorded later with an earlier day leaves the others their numbers. Several payments of one day are one
  -- entry with the lowest number; tax that comes due without a payment follows the payments before it.
  for rel in
    with due as (
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, inv.number, inv.currency,
           nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                            coalesce(e ->> 'category', 'S'), (e ->> 'on')::date), '') as grp,
           sum((e ->> 'vat')::bigint)::bigint as vat
      from jsonb_array_elements(v_points) e
      join public.invoices inv on inv.id = (e ->> 'id')::uuid
     where v_deferred -> (e ->> 'id') ? case when (e ->> 'goods')::boolean then 'goods' else 'rest' end
       and (e ->> 'on')::date between p_from and p_to
     group by 1, 2, 3, 4, 5
    having sum((e ->> 'vat')::bigint) <> 0
    )
    select due.id, due.d, due.number, due.currency, due.grp, due.vat,
           coalesce(min(n.part) filter (where n.day = due.d),
                    1 + coalesce(max(n.part) filter (where n.day < due.d), 0)) as part
      from due left join public.invoice_payment_numbers(p_workspace_id, v_deferred) n on n.invoice_id = due.id
     group by 1, 2, 3, 4, 5, 6
     order by 2, 3, 5
  loop
    v_new := public.posting_entry('other', 'vat_release', rel.d, rel.id, rel.number, rel.currency,
      public.posting_line(p_issuer_site_id, 'vat_pending', null, rel.d, rel.vat, true)
      || public.posting_line(p_issuer_site_id, 'vat_output', rel.grp, rel.d, rel.vat, false)) -> 0;
    if rel.part > 1 then v_new := v_new || jsonb_build_object('part', rel.part); end if;
    v_postings := array_append(v_postings, v_new);
  end loop;

  -- ── purchases and the money paid on them (0519, 0524) ─────────────────
  -- A purchase document names no issuer: the workspace's default issuer
  -- books it. A supplier's bill is owed to `suppliers`; a member's receipt
  -- is credited to the member's account (`customers`), which an invoice
  -- later nets or a reimbursement pays.
  -- A bill or credit note without a date is booked on the day it was approved.
  -- The deductible tax of a bought service that comes due with the money
  -- (`purchase_tax_lines`) waits on `vat_pending` until the bill is settled.
  if v_default then
    select coalesce(jsonb_object_agg(tl.line_id, true) filter (where tl.waits and tl.reason is null), '{}'::jsonb),
           coalesce(jsonb_object_agg(tl.purchase_id, true) filter (where tl.reason in ('no_rate', 'no_share', 'tax_not_rate')), '{}'::jsonb)
      into v_waiting, v_out from public.purchase_tax_lines(p_workspace_id) tl;
    for d in
      select pd.*, public.purchase_day(pd, v_tz) as day from public.purchase_documents pd
       where pd.workspace_id = p_workspace_id and pd.state = 'approved'
         and (pd.kind = 'member_receipt'
              or (pd.kind in ('bill', 'credit_note')
                  and exists (select 1 from public.purchase_obligations o
                               where o.purchase_id = pd.id and o.creditor_kind = 'supplier'))
              -- a credit note is not owed: it is set against its bill
              or (pd.kind = 'credit_note'
                  and (exists (select 1 from public.purchase_settlement_allocations a
                                where a.credit_document_id = pd.id)
                       or exists (select 1 from public.purchase_supplier_credits c
                                   where c.credit_document_id = pd.id))))
         and public.purchase_day(pd, v_tz) between p_from and p_to
       order by public.purchase_day(pd, v_tz), pd.original_reference
    loop
      v_day := d.day;
      v_sign := case when d.kind = 'credit_note' then -1 else 1 end;
      v_lines := '[]'::jsonb;
      v_gross := 0;
      -- A taxed line whose deductible share is not qualified yet is never
      -- guessed: the bill waits, named. So does a supplier's bill whose tax
      -- has no rate or does not follow from it, which the return leaves out.
      v_unqualified := v_out ? d.id::text or exists (select 1 from public.purchase_lines q
                                where q.purchase_id = d.id and coalesce(q.tax_cents, 0) <> 0
                                  and q.recoverable_tax_cents is null);
      if v_unqualified then
        v_blockers := v_blockers || jsonb_build_object('unclassifiedTax:' || d.original_reference,
          jsonb_build_object('block', 'unclassifiedTax', 'subject', d.original_reference));
        continue;
      end if;
      for pl in select * from public.purchase_lines where purchase_id = d.id order by line_no loop
        v_tax := coalesce(pl.tax_cents, 0);
        v_rec := coalesce(pl.recoverable_tax_cents, 0);
        v_net := coalesce(pl.net_cents, pl.gross_cents - v_tax);
        v_gross := v_gross + pl.gross_cents;
        v_grp := case when pl.tax_rate_percent is null then null
                      else nullif(public.posting_rate_group(v_country, pl.tax_rate_percent, 'S', v_day), '') end;
        -- What the line is for decides its debit (0587): equipment, stock,
        -- a prepayment or a deposit is not an operating cost; an unmapped
        -- role blocks, named, instead of falling back to `expenses`. Goods
        -- for resale are a purchase of goods where the book maps that kind.
        v_lines := v_lines || public.posting_line(p_issuer_site_id,
          case pl.recognition_kind
            when 'asset' then 'fixed_assets'
            when 'stock' then public.posting_goods_role(p_issuer_site_id, 'purchases_goods', 'stock', null, v_day)
            when 'prepayment' then 'prepayments'
            when 'deposit' then 'deposits'
            else 'expenses' end, null, v_day,
                                                  v_sign * (v_net + v_tax - v_rec), true);
        if v_rec <> 0 and v_waiting ? pl.id::text then
          v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_sign * v_rec, true);
        elsif v_rec <> 0 then
          v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, v_day, v_sign * v_rec, true);
        end if;
      end loop;
      v_lines := v_lines || public.posting_line(p_issuer_site_id,
        case when d.kind = 'member_receipt' then 'customers' else 'suppliers' end,
        null, v_day, v_sign * v_gross, false);
      v_postings := array_append(v_postings, public.posting_entry('purchases',
        case when d.kind = 'member_receipt' then 'member_receipt'
             when v_sign < 0 then 'supplier_credit_note' else 'supplier_bill' end,
        v_day, d.id, d.original_reference, d.currency, v_lines) -> 0);
    end loop;

    for pay in
      select a.amount_cents::bigint as amount, pd.id, pd.original_reference, pd.currency,
             coalesce(p.reported_paid_on, public.posting_day(a.created_datetime, v_tz, v_utc_days)) as paid_on,
             o.creditor_kind, a.payment_id
        from public.purchase_settlement_allocations a
        join public.purchase_obligations o on o.id = a.obligation_id
        join public.purchase_documents pd on pd.id = o.purchase_id
        left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_workspace_id and a.kind = 'payment'
         and pd.state = 'approved' and pd.kind in ('bill', 'credit_note', 'member_receipt')
         and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
       order by 5, a.created_datetime, a.id
    loop
      if pay.paid_on between p_from and p_to then
        v_postings := array_append(v_postings, (public.posting_entry('bank',
          case when pay.creditor_kind = 'member' then 'reimbursement' else 'supplier_payment' end,
          pay.paid_on, pay.id, pay.original_reference, pay.currency,
          public.posting_line(p_issuer_site_id,
            case when pay.creditor_kind = 'member' then 'customers' else 'suppliers' end,
            null, pay.paid_on, pay.amount, true)
          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false)) -> 0)
          || public.bank_line_out_facts(p_workspace_id, pay.payment_id));
      end if;
    end loop;

    -- ── money a supplier paid back for a credit note, and its taking-back ──
    -- Cost and tax were booked with the note: the money only settles what the supplier owed for it.
    for pay in
      select r.amount_cents as amount, pd.id, pd.original_reference, pd.currency, r.received_on as paid_on, bl.reference
        from public.purchase_supplier_refunds r
        join public.purchase_supplier_credits c on c.id = r.supplier_credit_id
        join public.purchase_documents pd on pd.id = c.credit_document_id
        join public.bank_statement_lines bl on bl.id = r.line_id
       where r.workspace_id = p_workspace_id and pd.state = 'approved' and r.received_on between p_from and p_to
       order by r.received_on, r.created_datetime, r.original_refund_id is not null, r.id
    loop
      v_postings := array_append(v_postings, (public.posting_entry('bank', 'supplier_refund',
        pay.paid_on, pay.id, pay.original_reference, pay.currency,
        public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, true)
        || public.posting_line(p_issuer_site_id, 'suppliers', null, pay.paid_on, pay.amount, false)) -> 0)
        || jsonb_build_object('value_date', pay.paid_on)
        || case when pay.reference <> '' then jsonb_build_object('bank_reference', pay.reference) else '{}'::jsonb end);
    end loop;

    -- ── a cost or an income booked from a movement, and its taking-back ──
    for pay in
      select e.id, e.direction, e.entry_day as paid_on, e.net_cents, e.deductible_cents, bl.currency, bl.reference, c.code,
             -- without a reference of the bank the start of the entry's id, the same for the row that takes it back
             coalesce(nullif(bl.reference, ''), left(coalesce(e.undoes_entry_id, e.id)::text, 8)) as number,
             case when e.undoes_entry_id is null then e.amount_cents else -e.amount_cents end as amount,
             case when e.undoes_entry_id is null then e.deductible_cents else -e.deductible_cents end as vat,
             case when e.deductible_cents > 0 then
               nullif(public.posting_rate_group(v_country, e.vat_percent, 'S', e.entry_day), '') end as grp
        from public.bank_line_entries e
        join public.bank_statement_lines bl on bl.id = e.line_id
        left join public.expense_categories c on c.id = e.category_id
       where e.workspace_id = p_workspace_id and e.entry_day between p_from and p_to
       order by e.entry_day, e.created_datetime, e.undoes_entry_id is not null, e.id
    loop
      if pay.direction = 'income' then
        v_lines := public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, true)
          || public.posting_line(p_issuer_site_id,
               public.posting_goods_role(p_issuer_site_id, 'other_income', 'revenue', null, pay.paid_on), null, pay.paid_on, pay.amount, false);
      else
        -- bank charges have the account of the fees of the bank where the book maps it
        v_lines := case when pay.code = 'bank_charges'
              and public.posting_goods_role(p_issuer_site_id, 'fees', 'expenses', 'bank', pay.paid_on) = 'fees'
            then public.posting_line(p_issuer_site_id, 'fees', 'bank', pay.paid_on, pay.amount - pay.vat, true)
            else public.posting_line(p_issuer_site_id, 'expenses', null, pay.paid_on, pay.amount - pay.vat, true) end
          || public.posting_line(p_issuer_site_id, 'vat_input', pay.grp, pay.paid_on, pay.vat, true)
          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false);
      end if;
      v_postings := array_append(v_postings, (public.posting_entry('bank', case when pay.direction = 'income' then 'bank_income' else 'bank_cost' end,
        pay.paid_on, pay.id, pay.number, pay.currency, v_lines) -> 0)
        || jsonb_build_object('value_date', pay.paid_on)
        || case when pay.reference <> '' then jsonb_build_object('bank_reference', pay.reference) else '{}'::jsonb end);
    end loop;

    -- ── the tax of bought services released as the bill is settled ──────
    -- One entry per settlement day and rate group, in the currency of the
    -- business, with the number of the settlement it follows.
    for rel in
      select r.purchase_id as id, r.tax_point as d, pd.original_reference as number, r.part,
             nullif(public.posting_rate_group(v_country, r.percent, 'S', r.tax_point), '') as grp,
             sum(r.deductible_cents)::bigint as vat
        from public.purchase_tax_points(p_workspace_id) r
        join public.purchase_documents pd on pd.id = r.purchase_id
       where r.released and r.tax_point between p_from and p_to
       group by 1, 2, 3, 4, 5
      having sum(r.deductible_cents) <> 0
       order by 2, 3, 1, 5
    loop
      v_new := public.posting_entry('other', 'vat_release', rel.d, rel.id, rel.number, v_space,
        public.posting_line(p_issuer_site_id, 'vat_input', rel.grp, rel.d, rel.vat, true)
        || public.posting_line(p_issuer_site_id, 'vat_pending', null, rel.d, rel.vat, false)) -> 0;
      if rel.part > 1 then v_new := v_new || jsonb_build_object('part', rel.part); end if;
      v_postings := array_append(v_postings, v_new);
    end loop;
  end if;

  -- ── the acquisition tax of a service bought abroad (0622) ────────────
  -- Dr vat_input (deductible) and Dr expenses (the rest) / Cr vat_output
  -- (the tax owed), on the expense's tax point (#3152).
  if v_default then
    for t in
      select a.expense_id, a.tax_point, a.percent,
             (sum(a.gross_cents - a.net_cents) filter (where a.category = 'acquisition'))::bigint as owed,
             coalesce(sum(a.gross_cents - a.net_cents) filter (where a.category in ('S', 'asset')), 0)::bigint as deductible
        from public.vat_input_amounts(p_workspace_id, p_from, p_to) a
       group by a.expense_id, a.tax_point, a.percent
      having count(*) filter (where a.category = 'acquisition') > 0
       order by a.tax_point, a.expense_id
    loop
      v_grp := public.posting_rate_group(v_country, t.percent, 'S', t.tax_point);
      v_postings := array_append(v_postings, public.posting_entry('purchases', 'acquisition_tax', t.tax_point,
        t.expense_id, left(t.expense_id::text, 8),
        (select ws.currency_code from public.workspaces ws where ws.id = p_workspace_id),
        public.posting_line(p_issuer_site_id, 'vat_input', v_grp, t.tax_point, t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'expenses', null, t.tax_point, t.owed - t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, t.tax_point, t.owed, false)) -> 0);
    end loop;
  end if;

  -- ── what no issuer answers for: taken out, counted and named ──────────
  if not isempty(v_unissued) then
    select coalesce(array_agg(e.p order by e.n) filter (where not e.left_out), '{}'),
           count(distinct e.p ->> 'document_id') filter (where e.left_out),
           (array_agg(coalesce(nullif(e.p ->> 'document_number', ''), e.p ->> 'document_id')
                      order by e.p ->> 'date', e.n) filter (where e.left_out))[1]
      into v_postings, v_n, v_grp
      from (select x.p, x.n,
                   (x.p ->> 'date')::date <@ v_unissued
                   and not exists (select 1 from public.invoices inv
                                    where inv.id = (x.p ->> 'document_id')::uuid
                                      and inv.site_id = p_issuer_site_id) as left_out
              from unnest(v_postings) with ordinality x(p, n)) e;
    if v_n > 0 then
      v_blockers := v_blockers || jsonb_build_object('documents_without_issuer',
        jsonb_build_object('block', 'documents_without_issuer', 'subject', v_grp, 'count', v_n));
    end if;
  end if;

  -- ── a purchase in another currency, at its recorded rate ──────────────
  -- A purchase document in another currency than the space's is booked,
  -- with its payments, in the space's currency at the rate recorded with it
  -- (`posting_at_rate`); each line keeps its original amount and the entry
  -- names its original currency and rate. Without a recorded rate the
  -- entry blocks, named `reference (currency)`. An invoice is issued in the
  -- space's currency and passes as it is.
  v_converted := '{}';
  for v_entry in select x.p from unnest(v_postings) with ordinality x(p, n) order by x.n loop
    if v_entry.p ->> 'currency' = v_space
       or v_entry.p ->> 'kind' not in ('supplier_bill', 'supplier_credit_note', 'member_receipt',
                                 'supplier_payment', 'supplier_refund', 'reimbursement') then
      v_converted := array_append(v_converted, v_entry.p);
      continue;
    end if;
    select * into v_fx from public.document_exchange_rates x
     where x.workspace_id = p_workspace_id and x.document_kind = 'purchase'
       and x.document_id = (v_entry.p ->> 'document_id')::uuid
       and x.currency = v_entry.p ->> 'currency' and x.functional_currency = v_space;
    if v_fx.id is null then
      v_grp := coalesce(nullif(v_entry.p ->> 'document_number', ''), v_entry.p ->> 'document_id')
               || ' (' || (v_entry.p ->> 'currency') || ')';
      v_blockers := v_blockers || jsonb_build_object('missingRate:' || v_grp,
        jsonb_build_object('block', 'missingRate', 'subject', v_grp));
      continue;
    end if;
    v_converted := array_append(v_converted,
      public.posting_at_rate(v_entry.p, v_space, v_fx.rate, v_fx.rate_date, v_fx.source));
  end loop;
  v_postings := v_converted;

  -- ── what blocks, each named once ──────────────────────────────────────
  select v_blockers || coalesce(jsonb_object_agg(b ->> 'block' || ':' || (b ->> 'subject'), b), '{}'::jsonb)
    into v_blockers
    from unnest(v_postings) p, jsonb_array_elements(p -> 'lines') l,
         lateral (select l -> 'blocked' as b) q
   where l ? 'blocked';

  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to),
    'postings', coalesce((
      select jsonb_agg(jsonb_set(p, '{lines}', coalesce((
               select jsonb_agg(l order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n)
                where not l ? 'blocked'), '[]'::jsonb))
             order by (p ->> 'date'), array_position(array['sales', 'bank', 'purchases', 'other'], p ->> 'journal'),
                      (p ->> 'document_number'), coalesce((p ->> 'part')::bigint, 1))
        from unnest(v_postings) p), '[]'::jsonb),
    'blockers', coalesce((select jsonb_agg(v order by k) from jsonb_each(v_blockers) e(k, v)), '[]'::jsonb));
end;
$function$;
revoke execute on function public.compute_postings(uuid, uuid, date, date) from public, anon;

select public.set_deskilo_schema_version(1408);
