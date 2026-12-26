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
-- When the tax on goods sold falls due in [p_country]: 'delivery', or null where goods and services have one rule. Read
-- apart from vat_tax_point_policy, whose answer the buyer's side and released apps know by its four columns.
create function public.vat_goods_tax_point(p_country text)
returns text language sql stable security definer set search_path = public as $fn$
  select x.v ->> 'goods'
    from (select t.value as v from public.tax_reference t
           where t.domain = 'tax_point' and t.key = 'policy'
             and t.country in (upper(btrim(coalesce(p_country, ''))), '*')
             and t.valid_from <= current_date and (t.valid_to is null or t.valid_to > current_date)
           order by (t.country = '*') limit 1) x
$fn$;
revoke execute on function public.vat_goods_tax_point(text) from public, anon, authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_legal_snapshot(uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $a$  return v_body || jsonb_build_object('fingerprint',$a$,
    $a$  -- goods fall due apart only where services wait for the money: a seller who chose invoices has one day for both
  if v_body ->> 'vat_exigibility' = 'payment' and public.vat_goods_tax_point(v_body ->> 'seller_country') is not null then
    v_body := v_body || jsonb_build_object('vat_exigibility_goods', public.vat_goods_tax_point(v_body ->> 'seller_country'));
  end if;
  return v_body || jsonb_build_object('fingerprint',$a$);
  if v_def is null then raise exception 'invoice_legal_snapshot is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- Freezes what an invoice is issued under. A credit note takes back tax that fell due by the rule of the invoice it
-- credits, whatever rule is in force on its own day, so it carries that invoice's key for goods, or none.
create or replace function public.invoice_legal_freeze()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_goods text;
  v_body jsonb;
begin
  if new.legal_snapshot is null then
    new.legal_snapshot := public.invoice_legal_snapshot(
      new.workspace_id, new.member_id, new.parties);
    if new.credit_of_invoice_id is not null then
      select i.legal_snapshot ->> 'vat_exigibility_goods' into v_goods
        from public.invoices i where i.id = new.credit_of_invoice_id and i.workspace_id = new.workspace_id;
      v_body := (new.legal_snapshot - 'fingerprint' - 'vat_exigibility_goods')
        || case when v_goods is null then '{}'::jsonb else jsonb_build_object('vat_exigibility_goods', v_goods) end;
      new.legal_snapshot := v_body || jsonb_build_object('fingerprint',
        encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
    end if;
    -- the dated rules the issue read, named, with the days that chose them
    new.legal_snapshot := public.invoice_legal_snapshot_ruled(new);
  end if;
  return new;
end
$fn$;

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

-- compute_postings: v_deferred says per invoice which part waits, and each part is booked and released on its own.
do $patch$
declare
  v_def text := pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, '  v_vat_role text;', '  v_wait bigint;');
  v_def := pg_temp.anchor_replace(v_def, $a$'category', a.category, 'vat', a.gross_cents - a.net_cents)), '[]'::jsonb)$a$,
    $a$'category', a.category, 'vat', a.gross_cents - a.net_cents, 'goods', a.at_delivery)), '[]'::jsonb)$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$from public.vat_return_amounts(p_workspace_id, '1900-01-01', '9999-12-31') a;$a$,
                                         $a$from public.vat_return_parts(p_workspace_id, '1900-01-01', '9999-12-31') a;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, (e ->> 'vat')::bigint as vat$a$,
    $a$select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, (e ->> 'vat')::bigint as vat, (e ->> 'goods')::boolean as goods$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    select docs.id
      from docs left join pts on pts.id = docs.id
     where docs.vat <> 0
     group by docs.id, docs.vat
    having coalesce(bool_or(pts.vat <> 0 and pts.d <> docs.issued), false)
        or coalesce(sum(pts.vat) filter (where pts.d = docs.issued), 0) <> docs.vat
  )
  select coalesce(jsonb_object_agg(late.id, true), '{}'::jsonb) into v_deferred from late;$a$,
    $a$    select docs.id, coalesce(bool_or(pts.goods), false) as split,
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
    into v_deferred from late where late.goods_wait or late.rest_waits;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$      v_vat_role := case when v_deferred ? i.id::text then 'vat_pending' else 'vat_output' end;
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, t.grp, t.net, t.vat, v_vat_role,
        public.posting_goods_part(i.lines, t.percent, t.category));$a$,
    $a$      v_lines := v_lines || public.posting_sale_by_tax_point(p_issuer_site_id, v_day, t.grp, t.net, t.vat,
        i.lines, t.percent, t.category, v_deferred -> i.id::text);$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$        select ((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint) as gross,$a$,
    $a$        select ((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint) as gross,
               (e ->> 'percent')::numeric as percent, coalesce(e ->> 'category', 'S') as category,$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$        v_tax := case when t.gross = 0 then 0 else (v_part * t.vat) / t.gross end;$a$,
    $a$        v_tax := case when t.gross = 0 then 0 else (v_part * t.vat) / t.gross end;
        -- what still waits is what no payment released; the tax of goods that fell due left vat_output instead
        v_wait := case
          when not coalesce(v_deferred -> m.id::text ? 'rest', false) then 0
          when not v_deferred -> m.id::text ? 'split' then v_tax
          else t.vat - public.posting_delivery_vat((select x.lines from public.invoices x where x.id = m.id), t.percent, t.category)
               - coalesce((select sum((e ->> 'vat')::bigint) from jsonb_array_elements(v_points) e
                            where e ->> 'id' = m.id::text and not (e ->> 'goods')::boolean
                              and (e ->> 'percent')::numeric = t.percent), 0) end;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$          || case when v_deferred ? m.id::text
                  then public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_tax, true)
                  else public.posting_line(p_issuer_site_id, 'vat_output', t.grp, v_day, v_tax, true) end;$a$,
    $a$          || public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_wait, true)
          || public.posting_line(p_issuer_site_id, 'vat_output', t.grp, v_day, v_tax - v_wait, true);$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$     where v_deferred ? (e ->> 'id')$a$,
    $a$     where v_deferred -> (e ->> 'id') ? case when (e ->> 'goods')::boolean then 'goods' else 'rest' end$a$);
  if v_def is null then raise exception 'compute_postings is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1408);
