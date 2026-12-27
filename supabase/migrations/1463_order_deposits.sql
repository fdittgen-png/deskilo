-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release records a payment of an order as before and gets the deposit invoice with it; the old keys of
-- the order's payment keep their meaning)
--
-- Money that comes in for a confirmed order before its invoice gets its deposit invoice and its VAT.
--
--   * A deposit belongs to a quote, to an order, or to both, and one made from a payment names that payment.
--   * A payment recorded on an order makes, once confirmed, a deposit invoice of exactly its amount and pays it. What the
--     issuer misses is kept on the payment and the invoice is made later from it.
--   * An order asks for a deposit without a quote; the final invoice takes off every deposit that stands.
--   * A payment taken back credits the deposit made from it.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with each pair [old, new] of [p_pairs] put in; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── whose deposit ───────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (which order or payment a deposit belongs to is as readable as the deposit)
alter table public.customer_quote_deposits add column if not exists order_id uuid references public.customer_orders (id) on delete restrict;
-- audience: all row readers (which order or payment a deposit belongs to is as readable as the deposit)
alter table public.customer_quote_deposits add column if not exists payment_ledger_id uuid unique references public.ledger_entries (id) on delete restrict;
alter table public.customer_quote_deposits alter column quote_id drop not null;
alter table public.customer_quote_deposits add constraint customer_quote_deposits_has_source check (quote_id is not null or order_id is not null);
create index if not exists customer_quote_deposits_order on public.customer_quote_deposits (order_id) where order_id is not null;
comment on column public.customer_quote_deposits.order_id is 'The confirmed order the deposit belongs to; null for one asked on its quote.';
comment on column public.customer_quote_deposits.payment_ledger_id is 'The payment this deposit was made from; null for a deposit that was asked before the money.';
-- audience: all row readers (which order or payment a deposit belongs to is as readable as the deposit)
alter table public.standalone_invoice_drafts add column if not exists deposit_order_id uuid references public.customer_orders (id) on delete restrict;
comment on column public.standalone_invoice_drafts.deposit_order_id is 'The order this draft asks a deposit of.';
create unique index if not exists standalone_invoice_drafts_one_open_order_deposit
  on public.standalone_invoice_drafts (deposit_order_id) where deposit_order_id is not null and status = 'draft';
-- audience: all row readers (which order or payment a deposit belongs to is as readable as the deposit)
alter table public.customer_order_payments add column if not exists deposit_missing text;
comment on column public.customer_order_payments.deposit_missing is 'What the issuer missed when the deposit invoice of this payment was to be made; null when nothing is missing.';

-- ── the split and the deduction ─────────────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.quote_deposit_split_left(p_frozen_lines jsonb, p_draft_lines jsonb, p_amount bigint, p_taken jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with line as (
    select x.o, (x.l ->> 'vat_percent')::numeric as percent, coalesce(x.l ->> 'vat_category', '') as category,
           -- the kind postings and the VAT return read a line by: goods, and everything else is a service
           case when x.l #>> '{commercial,supply}' = 'goods' or f.with_goods then 'goods' else 'service' end as kind,
           x.l #>> '{commercial,supply}' = 'property' as property,
           x.l #> '{commercial,sells}' is not null or f.with_goods as answered,
           case when f.with_goods then 'goods' else case x.l #>> '{commercial,supply}' when 'goods' then 'goods' when 'property' then 'service'
                else x.l #>> '{commercial,sells}' end end as sells,
           (x.l #>> '{commercial,amounts,gross_minor}')::numeric as gross,
           (select d ->> 'vat_rate_id' from jsonb_array_elements(p_draft_lines) d
             where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1) as rate_id
      from jsonb_array_elements(p_frozen_lines) with ordinality x (l, o)
     cross join lateral (
       select coalesce((select public.invoice_charge_fact(d, p_draft_lines) #>> '{charge,with}' = 'goods' from jsonb_array_elements(p_draft_lines) d
                         where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1), false) as with_goods) f),
  part as (
    select min(o) as first, percent, category, kind, bool_and(property) as property,
           case when bool_or(answered) and count(sells) = count(*) and min(sells) = max(sells) then min(sells) end as sells, sum(gross) as gross,
           (array_agg(rate_id order by o))[1] as rate_id, sum(sum(gross)) over () as whole
      from line group by percent, category, kind),
  -- what each rate still has: the deposits that stand took the rest
  still as (
    select p.first, p.percent, p.category, p.kind, p.property, p.sells, p.rate_id, r.gross, sum(r.gross) over () as whole
      from part p
     cross join lateral (
       select greatest(p.gross - coalesce(sum((t ->> 'gross_minor')::numeric), 0), 0) as gross
         from jsonb_array_elements(coalesce(p_taken, '[]'::jsonb)) t
        where (t ->> 'percent')::numeric = p.percent and t ->> 'category' = p.category and t ->> 'for' = p.kind) r),
  share as (
    select p.*, div(p_amount * p.gross, p.whole) as units,
           row_number() over (order by mod(p_amount * p.gross, p.whole) desc, p.first) as rank
      from still p where p.whole > 0 and p.gross > 0),
  final as (
    select s.*, s.units + case when s.rank <= p_amount - sum(s.units) over () then 1 else 0 end as cents from share s)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'percent', percent, 'category', category, 'for', kind, 'sells', sells,
           'supply', case when property then 'property' else 'general' end,
           'vat_rate_id', rate_id, 'gross_minor', cents::bigint)) order by first), '[]'::jsonb)
    from final where cents > 0
$function$;
revoke execute on function public.quote_deposit_split_left(jsonb, jsonb, bigint, jsonb) from public, anon, authenticated;

-- The split of a deposit where nothing was taken yet.
create or replace function public.quote_deposit_split(p_frozen_lines jsonb, p_draft_lines jsonb, p_amount bigint) returns jsonb
language sql immutable set search_path to 'public' as $fn$
  select public.quote_deposit_split_left(p_frozen_lines, p_draft_lines, p_amount, '[]'::jsonb)
$fn$;
revoke execute on function public.quote_deposit_split(jsonb, jsonb, bigint) from public, anon, authenticated;
-- Every deposit of an order and of the quote it was made from whose invoice still stands: not cancelled and not credited in full.
create or replace function public.order_deposits_standing(p_order_id uuid, p_quote_id uuid) returns setof public.customer_quote_deposits
language sql stable security definer set search_path to 'public' as $fn$
  select d.* from public.customer_quote_deposits d
    join public.invoices i on i.id = d.invoice_id
   where (d.order_id = p_order_id or d.quote_id = p_quote_id) and i.voided_at is null
     and i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                    where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                                      and c.voided_at is null), 0) > 0
$fn$;
comment on function public.order_deposits_standing(uuid, uuid) is 'Every deposit of an order and of the quote it was made from whose invoice still stands: not cancelled and not credited in full.';
revoke execute on function public.order_deposits_standing(uuid, uuid) from public, anon, authenticated;

-- What the standing deposits of an order took of each VAT rate and kind, less what their credit notes gave back.
create or replace function public.order_deposits_taken(p_order_id uuid, p_quote_id uuid) returns jsonb
language sql stable security definer set search_path to 'public' as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('percent', x.percent, 'category', x.category, 'for', x.kind, 'gross_minor', x.gross)), '[]'::jsonb)
    from (select (l ->> 'vat_percent')::numeric as percent, coalesce(l ->> 'vat_category', '') as category,
                 coalesce(l #>> '{commercial,deposit,for}', 'service') as kind,
                 sum((l ->> 'amount_cents')::bigint + coalesce((
                   select sum((c ->> 'amount_cents')::bigint) from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
                    where n.workspace_id = i.workspace_id and n.credit_of_invoice_id = i.id and n.voided_at is null
                      and c #>> '{commercial,credits_line_id}' = l #>> '{commercial,line_id}'), 0))::bigint as gross
            from public.order_deposits_standing(p_order_id, p_quote_id) d
            join public.invoices i on i.id = d.invoice_id
           cross join lateral jsonb_array_elements(i.lines) l group by 1, 2, 3) x
$fn$;
comment on function public.order_deposits_taken(uuid, uuid) is 'What the standing deposits of an order took of each VAT rate and kind, less what their credit notes gave back.';
revoke execute on function public.order_deposits_taken(uuid, uuid) from public, anon, authenticated;

-- What the deposits of an order that stand come to, less what their credit notes gave back.
create or replace function public.order_deposits_standing_minor(p_order public.customer_orders) returns bigint
language sql stable security definer set search_path to 'public' as $fn$
  select coalesce(sum((t ->> 'gross_minor')::bigint), 0)::bigint
    from jsonb_array_elements(public.order_deposits_taken(p_order.id, p_order.origin_quote_id)) t
$fn$;
comment on function public.order_deposits_standing_minor(public.customer_orders) is 'What the deposits of an order that stand come to, less what their credit notes gave back.';
revoke execute on function public.order_deposits_standing_minor(public.customer_orders) from public, anon, authenticated;

-- What was paid or asked in advance on an order: every deposit that stands, paid or not, and of its payments that count
-- what no deposit of the order took. So neither a deposit whose payment was taken back is lost, nor money counted twice:
-- a payment whose assignment was undone is the same money as what is open on the deposit made from it.
create or replace function public.customer_order_prepaid_minor(p_order public.customer_orders) returns bigint
language sql stable security definer set search_path to 'public' as $fn$
  select public.order_deposits_standing_minor(p_order) + coalesce(sum(greatest(a.counted_minor - (
           select coalesce(sum(p.amount_cents), 0) from public.invoice_match_payments p
            where p.payment_ledger_id = a.payment_id
              and p.invoice_id in (select d.invoice_id from public.customer_quote_deposits d
                                    where d.order_id = p_order.id or d.quote_id = p_order.origin_quote_id))
         - coalesce((select public.invoice_still_due_cents(d.invoice_id) from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d
                      where d.payment_ledger_id = a.payment_id), 0), 0)), 0)::bigint
    from public.customer_order_advances(p_order) a
$fn$;
comment on function public.customer_order_prepaid_minor(public.customer_orders) is 'What was paid or asked in advance on an order: every deposit that stands, and of its payments what no deposit of the order took.';
revoke execute on function public.customer_order_prepaid_minor(public.customer_orders) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.standalone_invoice_deposit_lines(p_draft standalone_invoice_drafts, p_lines jsonb, p_currency text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_quote uuid := p_draft.origin_quote_id;
  v_d public.customer_quote_deposits;
  v_inv public.invoices;
  v_label text;
  v_lines jsonb := '[]'::jsonb;
  v_part jsonb;
  v_count int := 0;
begin
  if v_quote is null and p_draft.origin_order_id is not null then
    select o.origin_quote_id into v_quote from public.customer_orders o
     where o.workspace_id = p_draft.workspace_id and o.id = p_draft.origin_order_id;
  end if;
  -- the invoices and the payments of the deposits are held until this invoice stands, then read again: a payment taken back,
  -- a credit note or a void at the same moment is either seen here or waits. A preview gives them free with its block.
  perform 1 from public.invoices i
   where i.id in (select d.invoice_id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d) order by i.id for update;
  perform 1 from public.invoice_matches x
   where x.invoice_id in (select d.invoice_id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d) order by x.invoice_id for update;
  for v_d in select * from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d order by d.asked_at, d.id loop
    v_count := v_count + 1;
    if public.invoice_settled_cents(v_d.invoice_id) < (select i.total_cents from public.invoices i where i.id = v_d.invoice_id) then
      return '{"lines": [], "missing": ["deposit_unpaid"]}'::jsonb;
    end if;
    if v_d.currency is distinct from p_currency then return '{"lines": [], "missing": ["currency"]}'::jsonb; end if;
    select * into v_inv from public.invoices i where i.id = v_d.invoice_id;
    select public.deposit_deduction_label(v_inv.number, nullif(w.default_locale, ''),
             public.quote_deposit_is_arrhes(w.id, p_draft.subject_member_id))
      into v_label from public.workspaces w where w.id = p_draft.workspace_id;
    -- each line of the deposit invoice less what its live credit notes gave back, their amounts being below zero; the price
    -- is below zero, not the quantity, so a credit note of the final invoice can still give the line back whole
    select coalesce(jsonb_agg((x.l - 'text') || jsonb_build_object('label', v_label, 'amount_cents', -r.gross,
             'commercial', ((x.l -> 'commercial') - 'description') || jsonb_build_object(
               'line_id', md5('deposit_deducted:' || p_draft.id::text || ':' || (x.l #>> '{commercial,line_id}'))::uuid,
               'unit_price', (x.l #> '{commercial,unit_price}') || jsonb_build_object('amount',
                 trim_scale(-r.gross::numeric / power(10::numeric, public.currency_minor_digits(v_d.currency)))::text),
               'amounts', (x.l #> '{commercial,amounts}') || jsonb_build_object(
                 'net_minor', (-r.net)::text, 'tax_minor', (-r.tax)::text, 'gross_minor', (-r.gross)::text),
               'deposit', jsonb_strip_nulls(jsonb_build_object('role', 'deducted', 'for', x.l #>> '{commercial,deposit,for}',
                                             'charges', x.l #>> '{commercial,deposit,charges}', 'invoice_id', v_inv.id)))) order by x.o), '[]'::jsonb)
      into v_part
      from jsonb_array_elements(v_inv.lines) with ordinality x (l, o)
      cross join lateral (
        select (x.l #>> '{commercial,amounts,net_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,net_minor}')::bigint), 0)::bigint as net,
               (x.l #>> '{commercial,amounts,tax_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,tax_minor}')::bigint), 0)::bigint as tax,
               (x.l #>> '{commercial,amounts,gross_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,gross_minor}')::bigint), 0)::bigint as gross
          from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
         where n.workspace_id = v_inv.workspace_id and n.credit_of_invoice_id = v_inv.id and n.voided_at is null
           and c #>> '{commercial,credits_line_id}' = x.l #>> '{commercial,line_id}') r
     where r.gross <> 0 or r.net <> 0;
    v_lines := v_lines || v_part;
  end loop;
  if p_lines is not null and exists (
       select 1 from jsonb_array_elements(p_lines || v_lines) l
        group by (l ->> 'vat_percent')::numeric, l ->> 'vat_category'
       having sum((l #>> '{commercial,amounts,gross_minor}')::bigint) < 0
           -- net and tax are rounded for each deposit: together they may pass the order's by a cent for each
           or sum((l #>> '{commercial,amounts,net_minor}')::bigint) < -v_count) then
    return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb;
  end if;
  return jsonb_build_object('lines', v_lines, 'missing', '[]'::jsonb);
end
$function$;
revoke execute on function public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts, jsonb, text) from public, anon, authenticated;

-- a deposit of a quote is below its total, and never more than what the deposits that stand left of it
select pg_temp.patch('public.quote_deposit_draft_lines(public.customer_quotes,uuid,numeric,bigint)', array[
  array[$a$  v_split jsonb;
begin$a$, $b$  v_split jsonb;
  v_taken jsonb;
  v_below bigint;
begin$b$],
  array[$a$  if v_amount <= 0 or v_amount >= v_total then$a$,
        $b$  v_taken := public.order_deposits_taken(v_order, p_quote.id);
  v_below := least(v_total, v_total + 1 - (select coalesce(sum((t ->> 'gross_minor')::bigint), 0) from jsonb_array_elements(v_taken) t));
  if v_amount <= 0 or v_amount >= v_below then$b$],
  array[$a$'below', v_total)$a$, $b$'below', v_below)$b$],
  array[$a$public.quote_deposit_split(v_frozen -> 'lines', v_typed, v_amount)$a$,
        $b$public.quote_deposit_split_left(v_frozen -> 'lines', v_typed, v_amount, v_taken)$b$]]);
select pg_temp.patch('public.quote_draft_guard()', array[
  array[$a$old.deposit_quote_id is not null)$a$, $b$old.deposit_quote_id is not null or old.deposit_order_id is not null)$b$],
  array[$a$new.deposit_quote_id is distinct from old.deposit_quote_id)$a$,
        $b$new.deposit_quote_id is distinct from old.deposit_quote_id
                           or new.deposit_order_id is distinct from old.deposit_order_id)$b$]]);
select pg_temp.patch('public.standalone_invoice_issue_core(uuid,public.members,public.standalone_invoice_drafts)', array[
  array[$a$if p_draft.deposit_quote_id is not null then$a$, $b$if p_draft.deposit_quote_id is not null or p_draft.deposit_order_id is not null then$b$],
  -- deposits may use the whole total up: the final invoice then comes to nothing
  array[$a$if v_total <= 0 and cardinality(v_missing) = 0 then$a$,
        $b$if (v_total < 0 or (v_total = 0 and jsonb_array_length(v_out -> 'lines') = 0)) and cardinality(v_missing) = 0 then$b$]]);

-- ── the deposit of an order ─────────────────────────────────────────────────────────────────────────────────────────
-- The revision of an order in force, also while an amendment is open: money came in for what was confirmed.
create or replace function public.order_revision_confirmed(p_order_id uuid) returns public.customer_order_revisions
language sql stable security definer set search_path to 'public' as $fn$
  select r.* from public.customer_order_revisions r where r.order_id = p_order_id and r.status = 'confirmed' and r.superseded_at is null
$fn$;
comment on function public.order_revision_confirmed(uuid) is 'The revision of an order in force, also while an amendment is open: money came in for what was confirmed.';
revoke execute on function public.order_revision_confirmed(uuid) from public, anon, authenticated;

-- Refuses while a deposit of the order is unpaid, asked or left without its payment, and names its invoice and what is open on it.
create or replace function public.order_deposit_unpaid_refused(p_order public.customer_orders) returns void
language plpgsql stable security definer set search_path to 'public' as $fn$
declare
  v record;
begin
  select i.number, public.invoice_still_due_cents(i.id) as due into v
    from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d join public.invoices i on i.id = d.invoice_id
   where public.invoice_settled_cents(i.id) < i.total_cents
     and public.invoice_still_due_cents(i.id) > 0
   order by d.asked_at limit 1;
  if v.number is not null then
    perform public.refuse('DKQ23', jsonb_build_object('number', v.number, 'due_minor', v.due), 'a deposit of this order is unpaid');
  end if;
end
$fn$;
comment on function public.order_deposit_unpaid_refused(public.customer_orders) is 'Refuses while a deposit of the order is unpaid, asked or left without its payment, and names its invoice and what is open on it.';
revoke execute on function public.order_deposit_unpaid_refused(public.customer_orders) from public, anon, authenticated;

-- The lines of a deposit on a confirmed order, split over what each VAT rate of the order in force still has.
create or replace function public.order_deposit_draft_lines(p_order public.customer_orders, p_draft_id uuid, p_percent numeric, p_amount bigint) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $fn$
declare
  v_rev public.customer_order_revisions := public.order_revision_confirmed(p_order.id);
  v_total bigint := (v_rev.frozen #>> '{totals,total_cents}')::bigint;
  v_taken jsonb := public.order_deposits_taken(p_order.id, p_order.origin_quote_id);
  v_left bigint;
  v_amount bigint;
  v_digits int;
  v_lang text;
  v_subject text;
  v_label text;
  v_split jsonb;
begin
  if (p_percent is null) = (p_amount is null) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount'), 'a deposit is a share or an amount');
  end if;
  if p_percent is not null and (p_percent <= 0 or p_percent >= 100 or scale(trim_scale(p_percent)) > 2) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'percent'), 'the share of a deposit is above 0 and below 100');
  end if;
  v_left := v_total - (select coalesce(sum((t ->> 'gross_minor')::bigint), 0) from jsonb_array_elements(v_taken) t);
  v_amount := coalesce(p_amount, round(v_total * p_percent / 100)::bigint);
  -- an order amended below what came in: the issuer names it like anything else it misses, and the payment stays a credit
  if v_amount > v_left then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_exceeds';
  end if;
  if v_amount <= 0 then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount', 'below', v_left), 'a deposit is above zero');
  end if;
  select public.currency_minor_digits(w.currency_code), nullif(w.default_locale, '') into v_digits, v_lang
    from public.workspaces w where w.id = p_order.workspace_id;
  v_subject := coalesce('{"fr": "commande ", "de": "Auftrag ", "es": "pedido ", "it": "ordine "}'::jsonb ->> lower(left(coalesce(v_lang, 'en'), 2)), 'order ')
               || p_order.reference;
  if p_percent is not null then
    v_subject := v_subject || ' (' || case when lower(left(coalesce(v_lang, 'en'), 2)) in ('fr', 'de', 'es', 'it')
      then replace(trim_scale(p_percent)::text, '.', ',') else trim_scale(p_percent)::text end || ' %)';
  end if;
  v_label := public.deposit_document_label(v_subject, v_lang, public.quote_deposit_is_arrhes(p_order.workspace_id, p_order.subject_member_id));
  v_split := public.quote_deposit_split_left(v_rev.frozen -> 'lines', v_rev.lines, v_amount, v_taken);
  return jsonb_build_object('amount_minor', v_amount, 'split', v_split, 'lines', (
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'line_id', md5('order_deposit:' || p_draft_id::text || ':' || s.o)::uuid,
             'description', v_label, 'quantity', '1',
             'unit_price', trim_scale((s.p ->> 'gross_minor')::numeric / power(10::numeric, v_digits))::text,
             'basis', 'gross', 'base_quantity', '1', 'supply', s.p ->> 'supply', 'sells', s.p ->> 'sells', 'vat_rate_id', s.p ->> 'vat_rate_id',
             'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
             'deposit', jsonb_build_object('role', 'asked', 'for', s.p ->> 'for', 'percent', trim_scale(p_percent),
               'charges', case when v_split @> '[{"for": "goods"}]'::jsonb then 'goods' end))) order by s.o)
      from jsonb_array_elements(v_split) with ordinality s (p, o)));
end
$fn$;
comment on function public.order_deposit_draft_lines(public.customer_orders, uuid, numeric, bigint) is 'The lines of a deposit on a confirmed order, split over what each VAT rate of the order in force still has.';
revoke execute on function public.order_deposit_draft_lines(public.customer_orders, uuid, numeric, bigint) from public, anon, authenticated;

-- Issues the deposit invoice over one amount received for an order, today and in the name of the person who recorded the payment.
create or replace function public.order_deposit_issue(p_order public.customer_orders, p_actor public.members, p_amount bigint, p_ledger_id uuid) returns uuid
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_draft public.standalone_invoice_drafts;
  v_id uuid := gen_random_uuid();
  v_rev public.customer_order_revisions := public.order_revision_confirmed(p_order.id);
  v_today date := public.workspace_today(p_order.workspace_id);
  v_invoice uuid;
begin
  insert into public.standalone_invoice_drafts
    (id, workspace_id, subject_member_id, service_date, due_on, purchase_order, lines, deposit_order_id)
  values (v_id, p_order.workspace_id, p_order.subject_member_id, v_today, v_today, v_rev.buyer_reference,
          public.order_deposit_draft_lines(p_order, v_id, null, p_amount) -> 'lines', p_order.id)
  returning * into v_draft;
  perform pg_advisory_xact_lock(hashtext(p_order.workspace_id::text));
  perform set_config('deskilo.quote_conversion', v_id::text, true);
  v_invoice := public.standalone_invoice_issue_core(p_order.workspace_id, p_actor, v_draft);
  perform set_config('deskilo.quote_conversion', '', true);
  insert into public.customer_quote_deposits (workspace_id, order_id, invoice_id, amount_minor, currency, asked_by_member_id, payment_ledger_id)
  select i.workspace_id, p_order.id, i.id, i.total_cents, i.currency, p_actor.id, p_ledger_id from public.invoices i where i.id = v_invoice;
  return v_invoice;
end
$fn$;
comment on function public.order_deposit_issue(public.customer_orders, public.members, bigint, uuid) is 'Issues the deposit invoice over one amount received for an order, today and in the name of the person who recorded the payment.';
revoke execute on function public.order_deposit_issue(public.customer_orders, public.members, bigint, uuid) from public, anon, authenticated;

-- Whether a payment on this order gets a deposit invoice: a confirmed sale without a final invoice, where the country knows one.
create or replace function public.order_deposit_applies(p_order public.customer_orders) returns boolean
language sql stable security definer set search_path to 'public' as $fn$
  select p_order.order_type <> 'return' and p_order.status = 'confirmed'
     and not exists (select 1 from public.customer_order_invoicings i where i.order_id = p_order.id)
     and public.quote_deposit_supported(p_order.workspace_id)
     and public.feature_effective(p_order.workspace_id, 'standaloneInvoicing')
$fn$;
comment on function public.order_deposit_applies(public.customer_orders) is 'Whether a payment on this order gets a deposit invoice: a confirmed sale without a final invoice, where the country knows one.';
revoke execute on function public.order_deposit_applies(public.customer_orders) from public, anon, authenticated;

-- Whether a payment recorded on this order makes a deposit invoice by itself. On a retail order the money comes with the
-- goods: its payment waits for the final invoice, and who takes money ahead there asks for a deposit.
create or replace function public.order_payment_makes_deposit(p_order public.customer_orders) returns boolean
language sql stable security definer set search_path to 'public' as $fn$
  select p_order.order_type <> 'retail' and public.order_deposit_applies(p_order)
$fn$;
comment on function public.order_payment_makes_deposit(public.customer_orders) is 'Whether a payment recorded on this order makes a deposit invoice by itself: not on a retail order, where the money comes with the goods.';
revoke execute on function public.order_payment_makes_deposit(public.customer_orders) from public, anon, authenticated;

-- What a payment of this amount makes: the deposit invoice with its VAT, what the issuer misses for it, or nothing. It runs the real issuer and rolls it back.
create or replace function public.order_deposit_worked(p_order public.customer_orders, p_amount bigint, p_actor_id uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_actor public.members;
  v_invoice uuid;
  v_vat bigint;
  v_currency text;
  v_message text;
  v_detail text;
begin
  if not public.order_payment_makes_deposit(p_order) then
    return jsonb_build_object('state', 'none', 'amount_minor', p_amount, 'vat_minor', 0, 'missing', '[]'::jsonb);
  end if;
  select * into v_actor from public.members m where m.id = p_actor_id;
  begin
    v_invoice := public.order_deposit_issue(p_order, v_actor, p_amount, null);
    select i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l), i.currency into v_vat, v_currency from public.invoices i where i.id = v_invoice;
    raise exception using message = 'order deposit dry run', errcode = 'DKI02';
  exception
    when sqlstate 'DKI02' then
      -- the issuer refuses with this code too: only the one raised here is the end of the dry run
      get stacked diagnostics v_message = message_text;
      if v_message <> 'order deposit dry run' then raise; end if;
    when sqlstate 'DKI01' then
      get stacked diagnostics v_message = message_text, v_detail = pg_exception_detail;
      if v_message <> 'invoice_essentials_missing' then raise; end if;
      return jsonb_build_object('state', 'missing', 'amount_minor', p_amount, 'vat_minor', 0, 'missing', to_jsonb(string_to_array(v_detail, ',')));
  end;
  return jsonb_build_object('state', 'made', 'amount_minor', p_amount, 'vat_minor', v_vat, 'currency', v_currency, 'missing', '[]'::jsonb);
end
$fn$;
comment on function public.order_deposit_worked(public.customer_orders, bigint, uuid) is 'What a payment of this amount makes: the deposit invoice with its VAT, what the issuer misses for it, or nothing. It runs the real issuer and rolls it back.';
revoke execute on function public.order_deposit_worked(public.customer_orders, bigint, uuid) from public, anon, authenticated;

-- Makes the deposit invoice of one confirmed payment of an order and pays it with that payment, once. What the issuer misses is kept on the payment, which stays a credit.
create or replace function public.order_deposit_make(p_ledger_id uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_ledger public.ledger_entries;
  v_link public.customer_order_payments;
  v_o public.customer_orders;
  v_actor public.members;
  v_invoice uuid;
  v_event uuid;
  v_message text;
  v_detail text;
  v_at timestamptz;
begin
  select p.* into v_link from public.customer_order_payments p join public.ledger_entries le on le.event_id = p.event_id
   where le.id = p_ledger_id and le.kind = 'credit' and le.category = 'payment';
  if v_link.event_id is null then return jsonb_build_object('state', 'none'); end if;
  -- the order first: whoever confirms holds only the payment's event, which nobody waits for while holding an order
  select * into v_o from public.customer_orders o where o.id = v_link.order_id for update;
  select d.invoice_id into v_invoice from public.customer_quote_deposits d where d.payment_ledger_id = p_ledger_id;
  if v_invoice is not null then return jsonb_build_object('state', 'made', 'invoice_id', v_invoice); end if;
  select * into v_ledger from public.ledger_entries le where le.id = p_ledger_id for update;
  if not public.order_payment_makes_deposit(v_o)
     or not exists (select 1 from public.customer_order_advances(v_o) a where a.payment_id = p_ledger_id and a.left_minor = v_ledger.amount_cents) then
    return jsonb_build_object('state', 'none');
  end if;
  select m.* into v_actor from public.members m join public.customer_order_advances(v_o) a on a.actor_member_id = m.id
   where a.event_id = v_link.event_id;
  begin
    v_invoice := public.order_deposit_issue(v_o, v_actor, v_ledger.amount_cents, p_ledger_id);
  exception when sqlstate 'DKI01' then
    get stacked diagnostics v_message = message_text, v_detail = pg_exception_detail;
    if v_message <> 'invoice_essentials_missing' then raise; end if;
    update public.customer_order_payments set deposit_missing = v_detail where event_id = v_link.event_id;
    return jsonb_build_object('state', 'missing', 'missing', to_jsonb(string_to_array(v_detail, ',')));
  end;
  update public.customer_order_payments set deposit_missing = null where event_id = v_link.event_id and deposit_missing is not null;
  perform public.match_invoice_part(v_actor, v_invoice, p_ledger_id, 'exact', '', v_ledger.amount_cents, null);
  -- the money was confirmed already: assigning it to its own deposit invoice asks nobody a second time. As at the till, the
  -- decision is kept in the history: it is the one of who confirmed the payment, or of who recorded one that nobody had to confirm
  select p.event_id into v_event from public.invoice_match_payments p where p.invoice_id = v_invoice and p.payment_ledger_id = p_ledger_id;
  perform public.counter_invoice_part_confirm(v_event, coalesce((
    select d.member_id from public.event_decisions d
     where d.event_id = v_link.event_id and d.decision = 'accept' and d.member_id is not null order by d.decided_at desc, d.id limit 1), v_actor.id));
  -- the VAT falls due on the day the money came in, which the return reads from the assignment; where the books of that day
  -- are closed it stays in the open period, as any payment that is assigned late
  select (v_ledger.occurred_on + time '12:00') at time zone w.timezone into v_at from public.workspaces w
   where w.id = v_o.workspace_id and v_ledger.occurred_on < public.workspace_today(w.id)
     and not public.book_period_closed(w.id, v_ledger.occurred_on);
  if v_at is not null then
    update public.invoice_match_payments set matched_at = v_at where invoice_id = v_invoice and payment_ledger_id = p_ledger_id;
    update public.invoice_matches set matched_at = v_at where invoice_id = v_invoice;
  end if;
  return jsonb_build_object('state', 'made', 'invoice_id', v_invoice);
end
$fn$;
comment on function public.order_deposit_make(uuid) is 'Makes the deposit invoice of one confirmed payment of an order and pays it with that payment, once. What the issuer misses is kept on the payment, which stays a credit.';
revoke execute on function public.order_deposit_make(uuid) from public, anon, authenticated;

-- Makes the deposit invoice when a payment recorded on an order is confirmed.
create or replace function public.order_deposit_on_credit() returns trigger
language plpgsql security definer set search_path to 'public' as $fn$
begin
  if exists (select 1 from public.customer_order_payments p where p.event_id = new.event_id) then
    perform public.order_deposit_make(new.id);
  end if;
  return new;
end
$fn$;
comment on function public.order_deposit_on_credit() is 'Makes the deposit invoice when a payment recorded on an order is confirmed.';
revoke execute on function public.order_deposit_on_credit() from public, anon, authenticated;

-- Holds the order a payment was recorded on, before anything else of that payment is held.
create or replace function public.order_payment_hold(p_ledger_id uuid) returns void
language sql security definer set search_path to 'public' as $fn$
  select 1 from public.customer_orders o
   where o.id in (select p.order_id from public.customer_order_payments p join public.ledger_entries le on le.event_id = p.event_id
                   where le.id = p_ledger_id) for update
$fn$;
comment on function public.order_payment_hold(uuid) is 'Holds the order a payment was recorded on, before anything else of that payment is held.';
revoke execute on function public.order_payment_hold(uuid) from public, anon, authenticated;

-- The payment of a deposit was taken back: the deposit made from it is credited in full. Where a final invoice took it off or a part of it was credited, what is left of it is unpaid again.
create or replace function public.order_deposit_payment_back(p_ledger_id uuid) returns void
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_d public.customer_quote_deposits;
  v_actor public.members;
begin
  select * into v_d from public.customer_quote_deposits d where d.payment_ledger_id = p_ledger_id;
  if v_d.id is null then return; end if;
  perform 1 from public.invoices i where i.id = v_d.invoice_id for update;
  delete from public.invoice_match_payments p where p.invoice_id = v_d.invoice_id and p.payment_ledger_id = p_ledger_id;
  delete from public.invoice_matches m where m.invoice_id = v_d.invoice_id and m.payment_ledger_id = p_ledger_id
     and not exists (select 1 from public.invoice_match_payments p where p.invoice_id = m.invoice_id);
  if public.deposit_deducted_by(v_d.invoice_id) is not null
     -- a payment taken back is a fact: a deposit credited in part cannot be credited whole, and that never refuses it
     or exists (select 1 from public.invoices c where c.workspace_id = v_d.workspace_id and c.credit_of_invoice_id = v_d.invoice_id and c.voided_at is null)
     or not exists (select 1 from public.order_deposits_standing(v_d.order_id, null) s where s.id = v_d.id) then return; end if;
  select * into v_actor from public.members m where m.workspace_id = v_d.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_actor.id is null then select * into v_actor from public.members m where m.id = v_d.asked_by_member_id; end if;
  perform public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor, md5('order_deposit_back:' || p_ledger_id::text)::uuid);
end
$fn$;
comment on function public.order_deposit_payment_back(uuid) is 'The payment of a deposit was taken back: the deposit made from it is credited in full, or what is left of it is unpaid again.';
revoke execute on function public.order_deposit_payment_back(uuid) from public, anon, authenticated;

-- Credits the deposit of an order when the payment that made it is taken back at the bank or at the counter.
create or replace function public.order_deposit_on_reversal() returns trigger
language plpgsql security definer set search_path to 'public' as $fn$
begin
  perform public.order_deposit_payment_back(new.payment_ledger_id);
  return new;
end
$fn$;
comment on function public.order_deposit_on_reversal() is 'Credits the deposit of an order when the payment that made it is taken back at the bank or at the counter.';
revoke execute on function public.order_deposit_on_reversal() from public, anon, authenticated;

-- Every deposit of an order that stands, also after the order was cancelled, and the payments whose deposit invoice is missing with the reason.
create or replace function public.order_deposits_json(p_order public.customer_orders) returns jsonb
language sql stable security definer set search_path to 'public' as $fn$
  select jsonb_build_object(
    'deposits', coalesce((select jsonb_agg(jsonb_build_object(
        'invoice_id', i.id, 'number', i.number, 'amount_minor', i.total_cents, 'vat_minor', i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l),
        'due_minor', greatest(i.total_cents - public.invoice_settled_cents(i.id), 0), 'from_payment', d.payment_ledger_id is not null,
        'asked_on', (d.asked_at at time zone w.timezone)::date) order by d.asked_at, d.id)
      from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d
      join public.invoices i on i.id = d.invoice_id join public.workspaces w on w.id = d.workspace_id), '[]'::jsonb),
    'deposits_missing', coalesce((select jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'amount_minor', a.left_minor,
        'missing', to_jsonb(string_to_array(p.deposit_missing, ','))) order by a.recorded_at, a.payment_id)
      from public.customer_order_advances(p_order) a join public.customer_order_payments p on p.event_id = a.event_id
     where p.deposit_missing is not null and a.left_minor > 0), '[]'::jsonb))
$fn$;
comment on function public.order_deposits_json(public.customer_orders) is 'Every deposit of an order that stands, also after the order was cancelled, and the payments whose deposit invoice is missing with the reason.';
revoke execute on function public.order_deposits_json(public.customer_orders) from public, anon, authenticated;

-- Refuses a payment an order does not take, for the page and for the command alike: a return, an order without a claim to
-- money in advance, another currency, a deposit that waits for its money, and more than what is left of the total.
create or replace function public.order_payment_refused(p_order public.customer_orders, p_amount bigint) returns void
language plpgsql stable security definer set search_path to 'public' as $fn$
declare
  v_rev public.customer_order_revisions := public.order_revision_confirmed(p_order.id);
  v_left bigint;
begin
  if p_order.order_type = 'return' then
    raise exception 'a return order is not paid' using errcode = 'DKQ11';
  end if;
  if p_order.status <> 'confirmed' or exists (select 1 from public.customer_order_invoicings i where i.order_id = p_order.id) then
    raise exception 'only a confirmed order without an invoice takes a payment in advance' using errcode = 'DKQ03';
  end if;
  -- a payment is in the business's currency, and an amount is never converted
  if upper(public.customer_order_revision_currency(v_rev))
     is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = p_order.workspace_id) then
    raise exception 'the order is in another currency than the business takes payments in'
      using errcode = 'DKQ06', detail = 'currency';
  end if;
  -- the money of a deposit is recorded on its own invoice: never a second document for the same money
  perform public.order_deposit_unpaid_refused(p_order);
  v_left := greatest(coalesce((v_rev.frozen #>> '{totals,total_cents}')::bigint, 0) - public.customer_order_prepaid_minor(p_order), 0);
  if p_amount > v_left then
    raise exception 'the payments of an order do not pass its total' using errcode = 'DKC18', detail = v_left::text;
  end if;
end
$fn$;
comment on function public.order_payment_refused(public.customer_orders, bigint) is 'Refuses a payment an order does not take, for the page and for the command alike.';
revoke execute on function public.order_payment_refused(public.customer_orders, bigint) from public, anon, authenticated;

-- What the page says before a payment of an order is recorded: the deposit invoice it makes and its VAT, what is missing for it, or that none is made.
create or replace function public.order_payment_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_amount_minor bigint) returns jsonb
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_actor public.members := public.customer_order_actor(p_workspace_id);
  v_o public.customer_orders;
begin
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then perform public.refuse('DKQ01', null, 'unknown order'); end if;
  if p_amount_minor is null or p_amount_minor <= 0 then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount'), 'a payment is above zero');
  end if;
  perform public.order_payment_refused(v_o, p_amount_minor);
  return public.order_deposit_worked(v_o, p_amount_minor, v_actor.id);
end
$fn$;
comment on function public.order_payment_deposit_v1(uuid, uuid, bigint) is 'What the page says before a payment of an order is recorded: the deposit invoice it makes and its VAT, what is missing for it, or that none is made.';
revoke execute on function public.order_payment_deposit_v1(uuid, uuid, bigint) from public, anon;
grant execute on function public.order_payment_deposit_v1(uuid, uuid, bigint) to authenticated;

-- Makes the deposit invoice of a payment of an order that has none yet, once what was missing is there. A second call answers the same invoice.
create or replace function public.make_order_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_payment_id uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_o public.customer_orders;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id for update;
  if v_o.id is null then perform public.refuse('DKQ01', null, 'unknown order'); end if;
  if not exists (select 1 from public.customer_order_advances(v_o) a where a.payment_id = p_payment_id) then
    perform public.refuse('DKQ01', null, 'unknown payment of this order');
  end if;
  return public.order_deposit_make(p_payment_id);
end
$fn$;
comment on function public.make_order_deposit_v1(uuid, uuid, uuid) is 'Makes the deposit invoice of a payment of an order that has none yet, once what was missing is there. A second call answers the same invoice.';
revoke execute on function public.make_order_deposit_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.make_order_deposit_v1(uuid, uuid, uuid) to authenticated;

-- The order a deposit is asked on, held; refused where none can be asked.
create or replace function public.order_deposit_order(p_workspace_id uuid, p_order_id uuid) returns public.customer_orders
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_o public.customer_orders;
begin
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id for update;
  if v_o.id is null then perform public.refuse('DKQ01', null, 'unknown order'); end if;
  if not public.quote_deposit_supported(p_workspace_id) then
    perform public.refuse('DKQ18', jsonb_build_object('reason', 'country', 'country',
      (select upper(btrim(coalesce(w.country_code, ''))) from public.workspaces w where w.id = p_workspace_id)),
      'a deposit invoice is not known in the country of this business');
  end if;
  if not public.order_deposit_applies(v_o) then
    perform public.refuse('DKQ03', null, 'a deposit is asked on a confirmed order without an invoice');
  end if;
  perform public.order_deposit_unpaid_refused(v_o);
  return v_o;
end
$fn$;
comment on function public.order_deposit_order(uuid, uuid) is 'The order a deposit is asked on, held; refused where none can be asked.';
revoke execute on function public.order_deposit_order(uuid, uuid) from public, anon, authenticated;

-- Refuses to ask more on an order than what neither a deposit nor a payment holds of its total yet.
create or replace function public.order_deposit_asked_refused(p_order public.customer_orders, p_amount bigint) returns void
language plpgsql stable security definer set search_path to 'public' as $fn$
declare
  v_left bigint := ((public.order_revision_confirmed(p_order.id)).frozen #>> '{totals,total_cents}')::bigint - public.customer_order_prepaid_minor(p_order);
begin
  if p_amount > v_left then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount', 'below', greatest(v_left, 0) + 1), 'a deposit is not above what is left of the order');
  end if;
end
$fn$;
comment on function public.order_deposit_asked_refused(public.customer_orders, bigint) is 'Refuses to ask more on an order than what neither a deposit nor a payment holds of its total yet.';
revoke execute on function public.order_deposit_asked_refused(public.customer_orders, bigint) from public, anon, authenticated;

-- Prepares a deposit asked on a confirmed order, with or without a quote behind it, and previews its invoice.
create or replace function public.prepare_order_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_percent numeric, p_amount_minor bigint, p_due_on date) returns jsonb
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_draft public.standalone_invoice_drafts;
  v_id uuid;
  v_new jsonb;
  v_preview jsonb;
begin
  perform public.customer_order_actor(p_workspace_id);
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  v_o := public.order_deposit_order(p_workspace_id, p_order_id);
  v_rev := public.customer_order_in_force(v_o.id);
  select * into v_draft from public.standalone_invoice_drafts d where d.deposit_order_id = v_o.id and d.status = 'draft' for update;
  v_id := coalesce(v_draft.id, gen_random_uuid());
  perform public.order_deposit_asked_refused(v_o, coalesce(p_amount_minor, round((v_rev.frozen #>> '{totals,total_cents}')::bigint * p_percent / 100)::bigint));
  v_new := public.order_deposit_draft_lines(v_o, v_id, p_percent, p_amount_minor);
  perform set_config('deskilo.quote_conversion', v_id::text, true);
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (id, workspace_id, subject_member_id, service_date, due_on, purchase_order, lines, deposit_order_id)
    values (v_id, p_workspace_id, v_o.subject_member_id, public.workspace_today(p_workspace_id), p_due_on, v_rev.buyer_reference,
            v_new -> 'lines', v_o.id) returning * into v_draft;
  else
    update public.standalone_invoice_drafts set service_date = public.workspace_today(p_workspace_id), due_on = p_due_on,
           lines = v_new -> 'lines', revision = revision + 1 where id = v_id returning * into v_draft;
  end if;
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_id, v_draft.revision);
  perform set_config('deskilo.quote_conversion', '', true);
  return jsonb_build_object('draft_id', v_id, 'draft_revision', v_draft.revision, 'amount_minor', v_new -> 'amount_minor',
    'percent', trim_scale(p_percent), 'preview', v_preview,
    'context_changed', not public.quote_deposit_as_asked(v_preview -> 'preview', v_new -> 'split'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$fn$;
comment on function public.prepare_order_deposit_v1(uuid, uuid, numeric, bigint, date) is 'Prepares a deposit asked on a confirmed order, with or without a quote behind it, and previews its invoice.';
revoke execute on function public.prepare_order_deposit_v1(uuid, uuid, numeric, bigint, date) from public, anon;
grant execute on function public.prepare_order_deposit_v1(uuid, uuid, numeric, bigint, date) to authenticated;

-- Issues the prepared deposit of an order; the same request answers the first invoice again.
create or replace function public.issue_order_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_draft_revision integer, p_request_id uuid, p_reviewed_digest text default null) returns jsonb
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_actor public.members := public.customer_order_actor(p_workspace_id);
  v_o public.customer_orders;
  v_draft public.standalone_invoice_drafts;
  v_percent numeric;
  v_new jsonb;
  v_prep jsonb;
  v_digest text;
  v_res jsonb;
begin
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  if p_request_id is null then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'request_id'), 'a request identity is needed');
  end if;
  select d.* into v_draft from public.financial_command_receipts r
    join public.standalone_invoice_drafts d on d.issued_invoice_id = r.invoice_id and d.deposit_order_id = p_order_id
   where r.workspace_id = p_workspace_id and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if v_draft.id is not null then
    return public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, p_draft_revision, p_request_id);
  end if;
  v_o := public.order_deposit_order(p_workspace_id, p_order_id);
  select * into v_draft from public.standalone_invoice_drafts d where d.deposit_order_id = v_o.id and d.status = 'draft' for update;
  if v_draft.id is null then perform public.refuse('DKQ03', null, 'prepare the deposit first'); end if;
  if v_draft.revision is distinct from p_draft_revision then
    perform public.refuse('DKQ02', null, 'the deposit changed since it was previewed');
  end if;
  -- worked out again from what is in force now: a payment or an amendment since the preview makes another deposit
  v_percent := (v_draft.lines #>> '{0,deposit,percent}')::numeric;
  v_new := public.order_deposit_draft_lines(v_o, v_draft.id, v_percent, case when v_percent is null then (
    select sum(round((l ->> 'unit_price')::numeric * power(10::numeric, public.currency_minor_digits(w.currency_code))))::bigint
      from public.workspaces w, jsonb_array_elements(v_draft.lines) l where w.id = p_workspace_id) end);
  if v_draft.lines is distinct from v_new -> 'lines' then
    perform public.refuse('DKQ02', null, 'the deposit no longer matches the order');
  end if;
  perform public.order_deposit_asked_refused(v_o, (v_new ->> 'amount_minor')::bigint);
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  v_digest := encode(sha256(convert_to(coalesce((v_prep -> 'preview')::text, ''), 'UTF8')), 'hex');
  if jsonb_array_length(v_prep -> 'missing') = 0 and not public.quote_deposit_as_asked(v_prep -> 'preview', v_new -> 'split')
     and p_reviewed_digest is distinct from v_digest then
    perform public.refuse('DKQ08', jsonb_build_object('digest', v_digest), 'the deposit differs from what was asked: review it first');
  end if;
  v_res := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  perform set_config('deskilo.quote_conversion', '', true);
  insert into public.customer_quote_deposits (workspace_id, quote_id, order_id, invoice_id, percent, amount_minor, currency, asked_by_member_id)
  select p_workspace_id, v_o.origin_quote_id, v_o.id, i.id, v_percent, i.total_cents, i.currency, v_actor.id
    from public.invoices i where i.id = (v_res ->> 'invoice_id')::uuid;
  return v_res;
end
$fn$;
comment on function public.issue_order_deposit_v1(uuid, uuid, integer, uuid, text) is 'Issues the prepared deposit of an order; the same request answers the first invoice again.';
revoke execute on function public.issue_order_deposit_v1(uuid, uuid, integer, uuid, text) from public, anon;
grant execute on function public.issue_order_deposit_v1(uuid, uuid, integer, uuid, text) to authenticated;

create trigger ledger_order_deposit after insert on public.ledger_entries
  for each row when (new.event_id is not null and new.kind = 'credit' and new.category = 'payment')
  execute function public.order_deposit_on_credit();
create trigger order_deposit_after_reversal after insert on public.bank_line_payment_reversals
  for each row execute function public.order_deposit_on_reversal();
create trigger order_deposit_after_reversal after insert on public.counter_payment_reversals
  for each row execute function public.order_deposit_on_reversal();

-- ── who records, reads and takes back ───────────────────────────────────────────────────────────────────────────────
drop function if exists public.record_order_payment_v1(uuid, uuid, integer, text, date, text, uuid);
-- restates 1284: 16 of 83 lines change
CREATE OR REPLACE FUNCTION public.record_order_payment_v1(p_workspace_id uuid, p_order_id uuid, p_amount_cents integer, p_method text, p_paid_on date, p_note text, p_request_id uuid, p_deposit_vat_minor bigint default null)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor uuid;
  v_o public.customer_orders;
  v_first public.customer_order_payments;
  v_event uuid;
  v_shown jsonb;
  v_ledger uuid;
begin
  -- the right to issue, before anything is told of the order
  v_actor := (public.customer_order_actor(p_workspace_id)).id;
  -- under the order's lock: two payments of one order are counted one after the other
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;

  select * into v_first from public.customer_order_payments p
   where p.workspace_id = p_workspace_id and p.request_id = p_request_id;
  if v_first.event_id is not null then
    -- a payment knows its request by who recorded it: another member's request of the same id would record a second one
    if v_first.order_id <> v_o.id or not exists (
         select 1 from public.customer_order_advances(v_o) a
          where a.event_id = v_first.event_id and a.actor_member_id = v_actor) then
      raise exception 'this request id was used for another payment' using errcode = 'DKC15';
    end if;
    -- answers the first payment, or refuses other words under its request
    return public.record_standalone_payment_v1(p_workspace_id, v_o.subject_member_id, p_amount_cents, p_note, p_method,
                                               p_paid_on, null, p_request_id);
  end if;

  -- the same check the page asks before it is recorded
  perform public.order_payment_refused(v_o, p_amount_cents);

  if p_deposit_vat_minor is not null then
    v_shown := public.order_deposit_worked(v_o, p_amount_cents, v_actor);
    if v_shown ->> 'state' <> 'made' or (v_shown ->> 'vat_minor')::bigint <> p_deposit_vat_minor then
      perform public.refuse('DKQ02', jsonb_build_object('vat_minor', v_shown -> 'vat_minor'), 'the VAT of the deposit invoice changed since it was shown');
    end if;
  end if;

  v_event := public.record_standalone_payment_v1(p_workspace_id, v_o.subject_member_id, p_amount_cents, p_note, p_method,
                                                 p_paid_on, null, p_request_id);
  insert into public.customer_order_payments (workspace_id, order_id, event_id, request_id)
  values (p_workspace_id, v_o.id, v_event, p_request_id)
  on conflict do nothing;
  -- the same request sent for two orders at once: the second finds the payment linked to the first
  if not found then
    raise exception 'this request id was used for another payment' using errcode = 'DKC15';
  end if;
  -- confirmed at once: its deposit invoice is made now; one that waits gets it with its confirmation
  select le.id into v_ledger from public.ledger_entries le
   where le.event_id = v_event and le.kind = 'credit' and le.category = 'payment';
  if v_ledger is not null then perform public.order_deposit_make(v_ledger); end if;
  return v_event;
end;
$function$;
comment on function public.record_order_payment_v1(uuid, uuid, integer, text, date, text, uuid, bigint) is 'Records a payment of a confirmed order in advance. Once confirmed it makes its deposit invoice where the country knows one; the VAT that was shown is checked when it is sent.';
revoke execute on function public.record_order_payment_v1(uuid, uuid, integer, text, date, text, uuid, bigint) from public, anon;
grant execute on function public.record_order_payment_v1(uuid, uuid, integer, text, date, text, uuid, bigint) to authenticated;

select pg_temp.patch('public.customer_order_payment(public.customer_orders)', array[array[
  $a$from public.customer_order_advances(o) a);$a$, $b$from public.customer_order_advances(o) a) || public.order_deposits_json(o);$b$]]);
-- an amendment is not confirmed below the deposits that stand, with the words of a closed rest; money paid in advance
-- without a deposit invoice does not stop it
select pg_temp.patch('public.confirm_customer_order_v1(uuid,uuid,integer,integer)', array[array[
  $a$  if v_o.order_type <> 'return' and public.document_delivery_address_missing($a$,
  $b$  if v_o.status = 'confirmed' and public.order_deposits_standing_minor(v_o) > (v_dry #>> '{result,total_cents}')::bigint then
    raise exception 'more was invoiced in advance than the changed order costs: credit the difference first' using errcode = 'DKQ16',
      detail = 'advance,' || (public.order_deposits_standing_minor(v_o) - (v_dry #>> '{result,total_cents}')::bigint)::text;
  end if;
  if v_o.order_type <> 'return' and public.document_delivery_address_missing($b$]]);
select pg_temp.patch('public.close_customer_order_rest_v1(uuid,uuid,integer,text,uuid,bigint)', array[array[
  $a$(select coalesce(sum(a.counted_minor), 0) from public.customer_order_advances(v_o) a)$a$, $b$public.customer_order_prepaid_minor(v_o)$b$]]);
select pg_temp.patch('public.move_payment_credit_v1(uuid,uuid,text,uuid)', array[
  array[$a$  select * into v_credit from public.ledger_entries where id = p_credit_id for update;$a$,
        $b$  perform public.order_payment_hold(p_credit_id);
  select * into v_credit from public.ledger_entries where id = p_credit_id for update;$b$],
  array[$a$  if exists (select 1 from public.invoice_match_payments p$a$,
        $b$  -- the deposit invoice made from this payment goes with it; an invoice somebody assigned it to still refuses
  perform public.order_deposit_payment_back(p_credit_id);
  if exists (select 1 from public.invoice_match_payments p$b$]]);
select pg_temp.patch('public.bank_line_take_back(uuid,uuid,uuid,uuid,text,uuid)', array[array[
  $a$  select * into v_credit from public.ledger_entries where id = p_ledger_id and workspace_id = p_ws for update;$a$,
  $b$  perform public.order_payment_hold(p_ledger_id);
  select * into v_credit from public.ledger_entries where id = p_ledger_id and workspace_id = p_ws for update;
  -- the deposit invoice made from this payment goes with it; an invoice somebody assigned it to still refuses
  perform public.order_deposit_payment_back(v_credit.id);$b$]]);
select pg_temp.patch('public.unmatch_bank_line_in_v1(uuid,text,uuid)', array[array[
  $a$  select * into v_line from public.bank_statement_lines where id = p_line_id for update;$a$,
  $b$  perform public.order_payment_hold((select l.payment_ledger_id from public.bank_statement_lines l where l.id = p_line_id));
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;$b$]]);

select public.set_deskilo_schema_version(1463);
