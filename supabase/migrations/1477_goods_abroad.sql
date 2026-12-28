-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release shows the general warning it knows; sending, confirming and issuing answer it with a refusal
-- whose named facts it prints as it prints any it does not know, and a quote or an order that is stopped is a draft it can save)
--
-- Goods sent abroad are said early and never guessed.
--
--   * One function answers for the goods of a document: where each line leaves from, where it goes, the customer's country, and
--     whether it can be invoiced, what is missing, or that it cannot be invoiced yet. Quote, order, invoice and preview read it.
--   * Goods for a customer at home that change hands or end in another country take the home VAT only after a person has said
--     that it is right: a record that is only added to.
--   * A customer without a country is asked for one before goods are invoiced. Documents without goods read it as before.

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

-- ── the record: who said that the home VAT is right, for which way ──────────────────────────────────────────────────────
-- audience: who may issue invoices or read finances, as the quotes and orders it belongs to
create table public.goods_home_vat_records (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  quote_id uuid,
  order_id uuid,
  country_from text not null check (country_from ~ '^[A-Z]{2}$'),
  country_to text not null check (country_to ~ '^[A-Z]{2}$'),
  -- who sends the goods: the business, the customer, or a carrier that one of the two ordered
  sender text not null check (sender in ('business', 'customer', 'carrier_business', 'carrier_customer')),
  reason text not null check (char_length(btrim(reason)) between 3 and 500),
  recorded_by_member_id uuid not null,
  recorded_on date not null,
  recorded_at timestamptz not null default clock_timestamp(),
  unique (workspace_id, id),
  check ((quote_id is null) <> (order_id is null)),
  foreign key (workspace_id, quote_id) references public.customer_quotes (workspace_id, id) on delete cascade,
  foreign key (workspace_id, order_id) references public.customer_orders (workspace_id, id) on delete cascade
);
comment on table public.goods_home_vat_records is
  'Who said that goods for a customer at home which change hands or end in another country take the home VAT: the way it holds for, who sends them, why, and the day. Only added to; the latest of a way is the one in force.';
create index goods_home_vat_records_quote on public.goods_home_vat_records (quote_id) where quote_id is not null;
create index goods_home_vat_records_order on public.goods_home_vat_records (order_id) where order_id is not null;
select public.ensure_system_columns('goods_home_vat_records');
select public.ensure_table_guards('public.goods_home_vat_records', array['issueInvoices', 'viewFinances']);

-- Keeps the record as it was written; it goes only with its document or its business.
create function public.goods_home_vat_records_append_only() returns trigger
language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE'
     and not exists (select 1 from public.customer_quotes q where q.id = old.quote_id)
     and not exists (select 1 from public.customer_orders o where o.id = old.order_id) then
    return old;
  end if;
  raise exception 'what was said about the VAT of goods is never changed or deleted' using errcode = 'DKQ24', detail = 'append_only';
end
$fn$;
revoke execute on function public.goods_home_vat_records_append_only() from public, anon, authenticated;
create trigger goods_home_vat_records_append_only before update or delete on public.goods_home_vat_records
  for each row execute function public.goods_home_vat_records_append_only();

-- a joined record keeps who said it
insert into public.member_column_decisions (table_name, column_name, decision, reason) values
('goods_home_vat_records', 'recorded_by_member_id', 'stays', 'says who did it, not whose it is');
select public.member_column_guards_set();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('goods_home_vat_records', null);
-- END EXPORT TABLE ROWS

-- ── the absence of a country stays visible ──────────────────────────────────────────────────────────────────────────────
select pg_temp.patch('public.standalone_invoice_buyer(uuid,uuid)', array[array[
  $o$    'tax_exemption_reason', coalesce(v_subject.vat_exemption_reason, ''));$o$,
  $n$    'tax_exemption_reason', coalesce(v_subject.vat_exemption_reason, ''))
    -- the country above is the business's own when the record says none, and this says so
    || case when v_country = '' then '{"country_missing": true}'::jsonb else '{}'::jsonb end;$n$]]);

select pg_temp.patch('public.document_addresses_set(uuid,uuid,jsonb)', array[
  array[$o$    'country_code', coalesce(nullif(v_own ->> 'country_code', ''), v_country));$o$,
        $n$    'country_code', coalesce(nullif(v_own ->> 'country_code', ''), v_country))
    || case when v_own ->> 'country_code' = '' then '{"country_assumed": true}'::jsonb else '{}'::jsonb end;$n$],
  array[$o$'phone', v_row.phone, 'note', v_row.note)$o$,
        $n$'phone', v_row.phone, 'note', v_row.note)
                || case when v_row.country_code = '' then '{"country_assumed": true}'::jsonb else '{}'::jsonb end$n$]]);

-- where the country of an address was filled in is no part of the place
select pg_temp.patch('public.document_address_place(jsonb)', array[array[
  $o$- 'label',$o$, $n$- 'label' - 'country_assumed',$n$]]);

-- ── the delivery term ──────────────────────────────────────────────────────────────────────────────────────────────────
-- The delivery terms a quote or an order can name, each with who sends the goods by it: one sender is proposed to whoever
-- says that the home VAT is right, of two none is. A term says nothing about the VAT.
create function public.delivery_terms() returns jsonb
language sql immutable set search_path = public as $fn$
  select '{"EXW": ["customer"], "FCA": ["carrier_customer"], "FAS": ["carrier_customer"], "FOB": ["carrier_customer"],
           "CPT": ["business", "carrier_business"], "CIP": ["business", "carrier_business"], "DAP": ["business", "carrier_business"],
           "DPU": ["business", "carrier_business"], "DDP": ["business", "carrier_business"], "CFR": ["business", "carrier_business"],
           "CIF": ["business", "carrier_business"]}'::jsonb;
$fn$;
revoke execute on function public.delivery_terms() from public, anon, authenticated;

-- The header [p_header] of a quote or an order with its delivery term checked: a code of the list and its place, both or none.
-- A header that does not name the key comes back as it is, so a save of an app that knows no term keeps the stored one.
create function public.delivery_term_clean(p_header jsonb) returns jsonb
language plpgsql immutable set search_path = public as $fn$
declare
  v_term jsonb := nullif(p_header -> 'delivery_term', 'null'::jsonb);
  v_place text := btrim(coalesce(v_term ->> 'place', ''));
begin
  if v_term is null then return p_header; end if;
  if jsonb_typeof(v_term) <> 'object' or v_term - 'code' - 'place' <> '{}'::jsonb then
    raise exception 'a delivery term is a code and its place' using errcode = 'DKQ06', detail = 'delivery_term';
  end if;
  if not public.delivery_terms() ? coalesce(v_term ->> 'code', '') then
    raise exception 'a delivery term has a code of the list' using errcode = 'DKQ06', detail = 'delivery_term_code';
  end if;
  if jsonb_typeof(v_term -> 'place') is distinct from 'string' or char_length(v_place) not between 1 and 80 or v_place ~ '[[:cntrl:]]' then
    raise exception 'a delivery term names its place, on one line' using errcode = 'DKQ06', detail = 'delivery_term_place';
  end if;
  return p_header || jsonb_build_object('delivery_term', jsonb_build_object('code', v_term ->> 'code', 'place', v_place));
end
$fn$;
revoke execute on function public.delivery_term_clean(jsonb) from public, anon, authenticated;

select pg_temp.patch('public.document_handover_clean(jsonb)', array[array[
  $o$  if v_sent is null then return p_header; end if;$o$,
  $n$  p_header := public.delivery_term_clean(p_header);
  if v_sent is null then return p_header; end if;$n$]]);
select pg_temp.patch('public.customer_quote_header_clean(uuid,jsonb)', array[array[
  $o$ - 'requested_on' - 'delivery_mode'$o$, $n$ - 'requested_on' - 'delivery_mode' - 'delivery_term'$n$]]);
select pg_temp.patch('public.customer_order_header_clean(uuid,jsonb)', array[array[
  $o$- 'delivery_mode' - 'addresses'$o$, $n$- 'delivery_mode' - 'delivery_term' - 'addresses'$n$]]);
-- the order takes the term its quote was accepted with
select pg_temp.patch('public.create_order_from_quote_v1(uuid,uuid)', array[array[
  $o$            || case when v_rev.header ? 'addresses'$o$,
  $n$            || case when v_rev.header ? 'delivery_term'
                    then jsonb_build_object('delivery_term', v_rev.header -> 'delivery_term') else '{}'::jsonb end
            || case when v_rev.header ? 'addresses'$n$]]);

-- a credit note names no term: it sends nothing
select pg_temp.patch('public.invoice_credit_note_whole_core(uuid,uuid,public.members,uuid)', array[array[
  $o$  select * into v_inv from public.invoices i where i.id = p_invoice_id;$o$,
  $n$  select * into v_inv from public.invoices i where i.id = p_invoice_id;
  v_inv.parties := v_inv.parties - 'delivery_term';$n$]]);
select pg_temp.patch('public.invoice_credit_note_lines_core(uuid,uuid,uuid,jsonb,public.members,text,jsonb)', array[array[
  $o$  p_reason := nullif(btrim(p_reason), '');$o$,
  $n$  v_inv.parties := v_inv.parties - 'delivery_term';
  p_reason := nullif(btrim(p_reason), '');$n$]]);

-- ── the one answer ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- The country the goods of the business [p_workspace_id] leave from: that of the site its sale place stands on, else ''.
create function public.goods_sale_country(p_workspace_id uuid) returns text
language sql stable security definer set search_path = public as $fn$
  select coalesce((select s.country_code
    from public.invoice_sale_place(p_workspace_id) p
    cross join lateral public.stock_place_stands(p.place_id) t
    join public.sites s on s.workspace_id = p_workspace_id and s.id = case t.kind
      when 'site' then t.id
      when 'level' then (select x.site_id from public.levels x where x.id = t.id)
      when 'office' then (select x.site_id from public.offices x where x.id = t.id)
      when 'desk' then (select x.site_id from public.desks x where x.id = t.id)
      when 'seat' then (select x.site_id from public.seats x where x.id = t.id) end
   limit 1), '');
$fn$;
revoke execute on function public.goods_sale_country(uuid) from public, anon, authenticated;

-- What can be said of goods for a customer in [p_customer], sold from [p_seller], that leave [p_from] and go to [p_to]; the
-- table of the pgTAP file goods_abroad and its twin in the app give the same words. 'ok' can be invoiced; 'customer_abroad'
-- cannot yet; the others name what is missing.
create function public.goods_abroad_answer(p_customer text, p_treatment text, p_seller text, p_from text, p_to text, p_said boolean)
returns text language sql stable set search_path = public as $fn$
  select case
    when c = '' then 'customer_country'
    when c <> s or coalesce(p_treatment, 'auto') not in ('auto', 'domestic') then 'customer_abroad'
    when t = '' then 'delivery_country'
    when f = s and t = s then 'ok'
    when p_said then 'ok'
    else 'home_vat' end
    from (select public.eu_country_code(p_customer) c, public.eu_country_code(p_seller) s,
                 public.eu_country_code(p_from) f, public.eu_country_code(p_to) t) x;
$fn$;
revoke execute on function public.goods_abroad_answer(text, text, text, text, text, boolean) from public, anon, authenticated;

-- Whose record the invoice reads the customer [p_subject] from: 'billing' and 'identity' are the business's own, 'person' is a
-- profile, which belongs to its person and is read by other businesses too. The order is the one of standalone_invoice_buyer.
create function public.customer_record_owner(p_workspace_id uuid, p_subject uuid) returns text
language sql stable security definer set search_path = public as $fn$
  select case
    when public.billing_party_buyer(p_workspace_id, p_subject) is not null then 'billing'
    -- a record that was erased is nobody's to fill in
    when public.member_profile_closed(p_subject) then 'person'
    when exists (select 1 from public.members m join public.profiles p on p.id = m.user_id
                  where m.id = p_subject and m.workspace_id = p_workspace_id) then 'person'
    when exists (select 1 from public.managed_identities i where i.member_id = p_subject and i.workspace_id = p_workspace_id) then 'identity'
    else 'person' end;
$fn$;
revoke execute on function public.customer_record_owner(uuid, uuid) from public, anon, authenticated;

-- Whether who asks may change the record [p_owner] of the customer [p_subject]: the right its own form asks for.
create function public.customer_record_may(p_workspace_id uuid, p_subject uuid, p_owner text) returns boolean
language sql stable security definer set search_path = public as $fn$
  select coalesce(case p_owner
    when 'billing' then public.has_permission(p_workspace_id, 'manageBillingCustomers')
    when 'identity' then public.can_manage_managed_profile(p_subject)
    else false end, false);
$fn$;
revoke execute on function public.customer_record_may(uuid, uuid, text) from public, anon, authenticated;

-- What the forms and the answer of a document start from: the customer's country as its record says it ('' without one), who
-- gives one that is missing (the business or the person) and whether who asks may, also for a saved address, the treatment,
-- the country the business sells from and the one its goods leave from.
create function public.goods_abroad_facts(p_workspace_id uuid, p_subject uuid) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'customer_country', case when b ? 'country_missing' then '' else public.eu_country_code(b ->> 'country') end,
    'country_by', case o when 'person' then 'person' else 'business' end,
    'country_may', public.customer_record_may(p_workspace_id, p_subject, o),
    'address_may', public.customer_record_may(p_workspace_id, p_subject, 'billing'),
    'treatment', b ->> 'vat_treatment', 'seller_country', public.eu_country_code(s),
    'from_country', coalesce(nullif(public.eu_country_code(public.goods_sale_country(p_workspace_id)), ''), public.eu_country_code(s)))
    from (select public.standalone_invoice_buyer(p_workspace_id, p_subject) b, public.member_issuer_country(p_workspace_id, p_subject) s,
                 public.customer_record_owner(p_workspace_id, p_subject) o) x;
$fn$;
revoke execute on function public.goods_abroad_facts(uuid, uuid) from public, anon, authenticated;

-- The record [p_record] as a page reads it: the way, who sends the goods, why, the day, and the name of who said it.
create function public.goods_home_vat_told(p_record public.goods_home_vat_records) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'id', p_record.id, 'from', p_record.country_from, 'to', p_record.country_to, 'sender', p_record.sender,
    'reason', p_record.reason, 'on', p_record.recorded_on,
    'by', coalesce((select nullif(coalesce(nullif(public.profile_full_name(p), ''), p.display_name), '')
                      from public.members m join public.profiles p on p.id = m.user_id
                     where m.id = p_record.recorded_by_member_id), ''));
$fn$;
revoke execute on function public.goods_home_vat_told(public.goods_home_vat_records) from public, anon, authenticated;

-- The records in force on the quote [p_quote_id] and the order [p_order_id]: the latest of each way. An order counts what was
-- said on its quote.
create function public.goods_home_vat_said(p_quote_id uuid, p_order_id uuid) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(x.r order by (x.r ->> 'from') collate "C", (x.r ->> 'to') collate "C"), '[]'::jsonb) from (
    select distinct on (h.country_from, h.country_to) public.goods_home_vat_told(h) as r
      from public.goods_home_vat_records h
     where h.quote_id = p_quote_id or h.order_id = p_order_id
        or h.quote_id = (select o.origin_quote_id from public.customer_orders o where o.id = p_order_id)
     order by h.country_from, h.country_to, h.recorded_at desc) x;
$fn$;
revoke execute on function public.goods_home_vat_said(uuid, uuid) from public, anon, authenticated;

-- The answer for the goods of a document: its state (ok, open, refused), what is missing, each goods line with its way, and
-- the records in force; with a delivery term also who sends the goods by it, which changes nothing of the rest. Null without goods. A null [p_header] is an invoice that knows no address: only its customer is asked
-- about. Goods that are not delivered change hands where they are.
create function public.document_goods_abroad(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_lines jsonb, p_quote_id uuid, p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_facts jsonb;
  v_said jsonb;
  v_lines jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
                  where e ->> 'supply' = 'goods') then return null; end if;
  v_facts := public.goods_abroad_facts(p_workspace_id, p_subject);
  if p_header is null then v_facts := v_facts || jsonb_build_object('from_country', v_facts -> 'seller_country'); end if;
  v_said := public.goods_home_vat_said(p_quote_id, p_order_id);
  select jsonb_agg(jsonb_build_object('line_id', w.e -> 'line_id', 'no', w.i, 'from', v_facts ->> 'from_country', 'to', w.goes,
           'address_id', w.d -> 'address_id',
           'answer', public.goods_abroad_answer(v_facts ->> 'customer_country', v_facts ->> 'treatment', v_facts ->> 'seller_country',
                       v_facts ->> 'from_country', w.goes,
                       v_said @> jsonb_build_array(jsonb_build_object('from', v_facts ->> 'from_country', 'to', w.goes)))) order by w.i)
    into v_lines
    from (select t.e, t.i, x.d, public.eu_country_code(case
                   when x.d is null then v_facts ->> 'from_country'
                   -- a country that was filled in is read again where it was missing
                   when x.d ? 'country_assumed' and x.d ->> 'source' = 'saved' then
                     (select a.country_code from public.customer_addresses a
                       where a.workspace_id = p_workspace_id and a.id::text = x.d ->> 'address_id')
                   when x.d ? 'country_assumed' then v_facts ->> 'customer_country'
                   else x.d ->> 'country_code' end) goes
            from jsonb_array_elements(p_lines) with ordinality t (e, i)
            cross join lateral (select public.document_line_destination(p_header, t.e) d) x
           where t.e ->> 'supply' = 'goods') w;
  return v_facts || jsonb_build_object('lines', v_lines, 'said', v_said,
    'needs', (select coalesce(jsonb_agg(distinct (l ->> 'answer') collate "C" order by (l ->> 'answer') collate "C"), '[]'::jsonb) from jsonb_array_elements(v_lines) l
               where l ->> 'answer' not in ('ok', 'customer_abroad')),
    'state', case when v_lines @> '[{"answer": "customer_abroad"}]' then 'refused'
                  when exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'answer' <> 'ok') then 'open' else 'ok' end)
    || case when p_header #>> '{delivery_term,code}' is not null and public.feature_effective(p_workspace_id, 'goodsDelivery') is true
            then jsonb_build_object('term', p_header -> 'delivery_term'
                   || jsonb_build_object('senders', public.delivery_terms() -> (p_header #>> '{delivery_term,code}'))) else '{}'::jsonb end;
end
$fn$;
revoke execute on function public.document_goods_abroad(uuid, uuid, jsonb, jsonb, uuid, uuid) from public, anon, authenticated;

-- What the answer [p_answer] stops, in the names a refusal uses: the customer's country once, everything else by its line.
create function public.goods_abroad_missing(p_answer jsonb) returns text[]
language sql immutable set search_path = public as $fn$
  select coalesce(array_agg(x.m order by x.n), '{}') from (
    select case l ->> 'answer' when 'customer_country' then 'goods_customer_country'
             when 'customer_abroad' then 'line_' || (l ->> 'no') || '_goods_cross_border'
             else 'line_' || (l ->> 'no') || '_goods_' || (l ->> 'answer') end m, min((l ->> 'no')::integer) n
      from jsonb_array_elements(coalesce(p_answer -> 'lines', '[]'::jsonb)) l
     where l ->> 'answer' <> 'ok' group by 1) x;
$fn$;
revoke execute on function public.goods_abroad_missing(jsonb) from public, anon, authenticated;

-- The dry run [p_dry] of a document with what the answer for its goods stops, each name once.
create function public.goods_abroad_joined(p_dry jsonb, p_answer jsonb) returns jsonb
language sql immutable set search_path = public as $fn$
  select p_dry || jsonb_build_object('missing', to_jsonb(g.m || array(
    select d from jsonb_array_elements_text(p_dry -> 'missing') with ordinality t (d, i) where d <> all (g.m) order by i)))
    from (select public.goods_abroad_missing(p_answer) m) g;
$fn$;
revoke execute on function public.goods_abroad_joined(jsonb, jsonb) from public, anon, authenticated;

-- ── the pages, sending and confirming read it ───────────────────────────────────────────────────────────────────────────
select pg_temp.patch('public.customer_quote_json(public.customer_quotes)', array[array[
  $o$        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),$o$,
  $n$        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        -- what can be invoiced of its goods and what is missing; a revision that no longer holds asks nothing
        'goods_abroad', case when r.superseded_at is null then
          public.document_goods_abroad(q.workspace_id, q.subject_member_id, r.header, r.lines, q.id, null) end,$n$]]);
select pg_temp.patch('public.customer_order_json(public.customer_orders)', array[array[
  $o$        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),$o$,
  $n$        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        -- what can be invoiced of its goods and what is missing; a return is never invoiced
        'goods_abroad', case when r.superseded_at is null and o.order_type <> 'return' then
          public.document_goods_abroad(o.workspace_id, o.subject_member_id, r.header, r.lines, null, o.id) end,$n$]]);

select pg_temp.patch('public.send_customer_quote_v1(uuid,uuid,integer,integer)', array[array[
  $o$  if jsonb_array_length(v_dry -> 'missing') > 0 then$o$,
  $n$  v_dry := public.goods_abroad_joined(v_dry, public.document_goods_abroad(p_workspace_id, v_q.subject_member_id,
                                                                              v_rev.header, v_rev.lines, v_q.id, null));
  if jsonb_array_length(v_dry -> 'missing') > 0 then$n$]]);
select pg_temp.patch('public.confirm_customer_order_v1(uuid,uuid,integer,integer)', array[array[
  $o$  if jsonb_array_length(v_dry -> 'missing') > 0 then$o$,
  $n$  if v_o.order_type <> 'return' then
    v_dry := public.goods_abroad_joined(v_dry, public.document_goods_abroad(p_workspace_id, v_o.subject_member_id,
                                                                                v_rev.header, v_rev.lines, null, v_o.id));
  end if;
  if jsonb_array_length(v_dry -> 'missing') > 0 then$n$]]);

-- ── the issuer ──────────────────────────────────────────────────────────────────────────────────────────────────────────
-- The answer for the goods of the invoice draft [p_draft]: with the addresses and records of the order or the quote it is
-- made from, and of the customer alone when it is written free.
create function public.invoice_goods_abroad(p_draft public.standalone_invoice_drafts) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_order uuid := coalesce(p_draft.origin_order_id, p_draft.deposit_order_id);
  v_quote uuid := coalesce(p_draft.origin_quote_id, p_draft.deposit_quote_id);
  v_header jsonb;
  v_lines jsonb := p_draft.lines;
begin
  if v_order is not null then
    -- the confirmed revision, also while a change of it is open
    select r.header, r.lines into v_header, v_lines from public.customer_order_revisions r
     where r.order_id = v_order and r.status = 'confirmed' order by r.revision desc limit 1;
  elsif v_quote is not null then
    select r.header, r.lines into v_header, v_lines from public.customer_quote_revisions r
     where r.quote_id = v_quote and r.status = 'sent'
     order by exists (select 1 from public.customer_quote_decisions d where d.revision_id = r.id) desc, r.revision desc limit 1;
  end if;
  return public.document_goods_abroad(p_draft.workspace_id, p_draft.subject_member_id, v_header, coalesce(v_lines, p_draft.lines),
                                      v_quote, v_order);
end
$fn$;
revoke execute on function public.invoice_goods_abroad(public.standalone_invoice_drafts) from public, anon, authenticated;

-- one country has one code: Greece is EL and GR
select pg_temp.patch('public.standalone_invoice_goods_input(uuid,jsonb,integer,text,text,text)', array[array[
  $o$  if upper(btrim(coalesce(p_seller_country, ''))) <> upper(btrim(coalesce(p_buyer_country, '')))$o$,
  $n$  if public.eu_country_code(p_seller_country) <> public.eu_country_code(p_buyer_country)$n$]]);

-- a dry run works out amounts; the document it is for asks about its goods itself, so closing the rest of an order that was
-- confirmed is not stopped by a country nobody asked for then. The setting ends with the block that is always rolled back.
select pg_temp.patch('public.customer_quote_dry_run(uuid,public.members,uuid,jsonb,date)', array[array[
  $o$    v_id := public.standalone_invoice_issue_core($o$,
  $n$    perform set_config('deskilo.goods_abroad_apart', '1', true);
    v_id := public.standalone_invoice_issue_core($n$]]);

select pg_temp.patch('public.standalone_invoice_issue_core(uuid,public.members,public.standalone_invoice_drafts)', array[
  array[$o$  v_place_vat text;
begin$o$, $n$  v_place_vat text;
  v_abroad jsonb; -- the answer for the goods of this invoice; null without goods and in a dry run
  v_said jsonb;
begin$n$],
  array[$o$  v_capacity := coalesce(public.invoice_legal_snapshot($o$,
        $n$  -- a document with goods never reads a missing country as the home one: it asks, and only a dry run counts on
  if v_buyer ? 'country_missing' and exists (select 1 from jsonb_array_elements(p_draft.lines) e where e ->> 'supply' = 'goods') then
    v_buyer_country := v_seller_country;
  end if;
  v_buyer := v_buyer - 'country_missing';
  if coalesce(current_setting('deskilo.goods_abroad_apart', true), '') <> '1' then
    v_abroad := public.invoice_goods_abroad(p_draft);
    v_missing := v_missing || array(select m from unnest(public.goods_abroad_missing(v_abroad)) m where m not like '%\_goods\_cross\_border');
  end if;
  v_capacity := coalesce(public.invoice_legal_snapshot($n$],
  array[$o$      if v_place is not null then
        v_out := jsonb_set(v_out, '{line,commercial,place_country}', to_jsonb(v_place));
      end if;$o$,
        $n$      if v_place is not null then
        v_out := jsonb_set(v_out, '{line,commercial,place_country}', to_jsonb(v_place));
      end if;
      -- goods at home for the VAT that left the country: the line names the record. Its reason and who said it stay in the
      -- record, because the customer reads the lines
      if v_supply = 'goods' and v_abroad is not null then
        select s - 'reason' - 'by' into v_said from jsonb_array_elements(v_abroad -> 'lines') l
          join jsonb_array_elements(v_abroad -> 'said') s on s ->> 'from' = l ->> 'from' and s ->> 'to' = l ->> 'to'
         where l -> 'line_id' = v_in -> 'line_id'
           and (l ->> 'from' <> v_abroad ->> 'seller_country' or l ->> 'to' <> v_abroad ->> 'seller_country') limit 1;
        if found then v_out := jsonb_set(v_out, '{line,commercial,home_vat}', v_said); end if;
      end if;$n$],
  -- a copy of its own, which the signature covers: what the order says later changes nothing here
  array[$o$  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);$o$,
        $n$  -- the delivery term of the order or the quote whose goods are invoiced
  if v_abroad ? 'term' and coalesce(p_draft.origin_order_id, p_draft.origin_quote_id) is not null
     and exists (select 1 from jsonb_array_elements(p_draft.lines) e where e ->> 'supply' = 'goods') then
    v_parties := v_parties || jsonb_build_object('delivery_term', (v_abroad -> 'term') - 'senders');
  end if;
  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);$n$]]);

-- ── what a person supplies ──────────────────────────────────────────────────────────────────────────────────────────────
-- The facts a form of a quote or an order starts from, for the customer [p_subject]: goods_abroad_facts for who issues invoices.
create function public.goods_abroad_facts_v1(p_workspace_id uuid, p_subject uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.issuing_member(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  return public.goods_abroad_facts(p_workspace_id, p_subject);
end
$fn$;
revoke execute on function public.goods_abroad_facts_v1(uuid, uuid) from public, anon;
grant execute on function public.goods_abroad_facts_v1(uuid, uuid) to authenticated;

-- Who said that the home VAT is right for the goods of the invoice [p_invoice_id]: the records its lines name, for who issues
-- invoices or sees the finances. The customer reads the lines, which say neither the reason nor the name.
create function public.invoice_goods_home_vat_v1(p_workspace_id uuid, p_invoice_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  -- either right is enough: the one the reader holds is the one that is asked for
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'viewFinances') then 'viewFinances' else 'issueInvoices' end,
    p_refusal => 'you may not read who confirmed the VAT of this invoice');
  return (
    select coalesce(jsonb_agg(public.goods_home_vat_told(h) order by h.country_from collate "C", h.country_to collate "C"), '[]'::jsonb)
      from public.goods_home_vat_records h
     where h.workspace_id = p_workspace_id
       and h.id::text in (select l #>> '{commercial,home_vat,id}'
                            from public.invoices i
                            cross join lateral jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) l
                           where i.id = p_invoice_id and i.workspace_id = p_workspace_id));
end
$fn$;
revoke execute on function public.invoice_goods_home_vat_v1(uuid, uuid) from public, anon;
grant execute on function public.invoice_goods_home_vat_v1(uuid, uuid) to authenticated;

-- Records that the home VAT is right for the goods of a quote or an order ([p_kind]) that go from [p_from] to [p_to], who sends
-- them and why. Said again in the same words it adds nothing. Answers with the document's answer.
create function public.record_goods_home_vat_v1(p_workspace_id uuid, p_kind text, p_document_id uuid, p_from text, p_to text,
                                                p_sender text, p_reason text) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members := public.issuing_member(p_workspace_id);
  v_quote uuid; v_order uuid; v_subject uuid; v_status text;
  v_header jsonb; v_lines jsonb; v_answer jsonb;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if p_kind = 'quote' then
    select q.id, q.subject_member_id, q.status into v_quote, v_subject, v_status from public.customer_quotes q
     where q.id = p_document_id and q.workspace_id = p_workspace_id for update;
    select r.header, r.lines into v_header, v_lines from public.customer_quote_revisions r
     where r.quote_id = v_quote order by r.revision desc limit 1;
  elsif p_kind = 'order' then
    select o.id, o.subject_member_id, o.status into v_order, v_subject, v_status from public.customer_orders o
     where o.id = p_document_id and o.workspace_id = p_workspace_id for update;
    select r.header, r.lines into v_header, v_lines from public.customer_order_revisions r
     where r.order_id = v_order order by r.revision desc limit 1;
  end if;
  if v_subject is null then raise exception 'unknown document' using errcode = 'DKQ01'; end if;
  if v_status not in ('draft', 'sent', 'accepted', 'confirmed') then
    raise exception 'this document is no longer invoiced' using errcode = 'DKQ03';
  end if;
  if p_sender is null or p_sender not in ('business', 'customer', 'carrier_business', 'carrier_customer') then
    raise exception 'say who sends the goods' using errcode = 'DKQ24', detail = 'sender';
  end if;
  if char_length(v_reason) not between 3 and 500 then
    raise exception 'say in a few words why the home VAT is right' using errcode = 'DKQ24', detail = 'reason';
  end if;
  v_answer := public.document_goods_abroad(p_workspace_id, v_subject, v_header, v_lines, v_quote, v_order);
  if not coalesce(v_answer -> 'lines' @> jsonb_build_array(jsonb_build_object('from', p_from, 'to', p_to)), false) then
    raise exception 'no goods of this document go that way' using errcode = 'DKQ24', detail = 'way';
  end if;
  if not v_answer -> 'said' @> jsonb_build_array(jsonb_build_object('from', p_from, 'to', p_to, 'sender', p_sender, 'reason', v_reason)) then
    insert into public.goods_home_vat_records (workspace_id, quote_id, order_id, country_from, country_to, sender, reason,
                                               recorded_by_member_id, recorded_on)
    values (p_workspace_id, v_quote, v_order, p_from, p_to, p_sender, v_reason, v_actor.id, public.workspace_today(p_workspace_id));
  end if;
  return public.document_goods_abroad(p_workspace_id, v_subject, v_header, v_lines, v_quote, v_order);
end
$fn$;
revoke execute on function public.record_goods_home_vat_v1(uuid, text, uuid, text, text, text, text) from public, anon;
grant execute on function public.record_goods_home_vat_v1(uuid, text, uuid, text, text, text, text) to authenticated;

-- Gives the customer [p_subject] the country its record lacks, where the invoice reads it: the billing record or the managed
-- identity; with [p_address_id] the saved address that lacks one. Each asks for the right its own form asks for. A person with
-- a profile adds it there, so for one it is refused. A country that stands is never replaced here.
create function public.supply_customer_country_v1(p_workspace_id uuid, p_subject uuid, p_country text, p_address_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_code text := public.eu_country_code(p_country);
  v_owner text := case when p_address_id is not null then 'billing' else public.customer_record_owner(p_workspace_id, p_subject) end;
  v_missing boolean := public.standalone_invoice_buyer(p_workspace_id, p_subject) ? 'country_missing';
begin
  perform public.issuing_member(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  if v_owner = 'billing' then
    perform public.billing_manage_guard(p_workspace_id);
  elsif v_owner = 'identity' and not public.customer_record_may(p_workspace_id, p_subject, v_owner) then
    raise exception 'not allowed to manage this profile' using errcode = 'DKN01';
  end if;
  if public.country_known(v_code, 'postal') is not true then
    raise exception 'an unknown country' using errcode = 'DKQ24', detail = 'country';
  end if;
  if p_address_id is not null then
    update public.customer_addresses set country_code = v_code, revision = revision + 1
     where id = p_address_id and workspace_id = p_workspace_id and member_id = p_subject and country_code = '';
  elsif v_missing and v_owner = 'billing' then
    update public.billing_parties set country_code = v_code, revision = revision + 1
     where member_id = p_subject and workspace_id = p_workspace_id;
  elsif v_missing and v_owner = 'identity' then
    update public.managed_identities set identity = identity || jsonb_build_object('country_code', v_code)
     where member_id = p_subject and workspace_id = p_workspace_id;
    update public.members m set managed_identity = public.managed_identity_public(i.identity)
      from public.managed_identities i where m.id = p_subject and i.member_id = m.id;
  elsif v_missing then
    raise exception 'this person keeps their own details' using errcode = 'DKQ24', detail = 'own_profile';
  end if;
  return public.goods_abroad_facts(p_workspace_id, p_subject);
end
$fn$;
revoke execute on function public.supply_customer_country_v1(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.supply_customer_country_v1(uuid, uuid, text, uuid) to authenticated;

select public.set_deskilo_schema_version(1477);
