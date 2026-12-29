-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An invoice sent to a linked business that is refused there: the seller reads the day and the reason only where the buyer has switched
-- that on, before the refusal, and reads nothing more. Off, a refused invoice, an opened one and one nobody opened read alike. And two
-- invoices with one number, date and total are one only when due date, lines and account do not differ. Rolled back.
begin;
select plan(64);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8001-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as user n (an assistant acting for them when p_client): its answer, or ERR and the code
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-linked"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- user n delivers invoice p_inv
create or replace function pg_temp.deliver(n int, p_inv int, p_req int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.deliver_linked_invoice_v1(%L, %L)::text', pg_temp.u(p_inv), pg_temp.u(p_req)), p_client)
$f$;
-- an issued invoice of business 101 to member p_member, of one line per pair of net and rate
create or replace function pg_temp.issue(p_id int, p_number text, p_nets int[], p_pcts numeric[], p_member int default 301, p_credits int default null,
  p_vat text default 'DE123456789')
returns void language plpgsql as $f$
declare s int := case when p_credits is null then 1 else -1 end; v_lines jsonb; v_totals jsonb;
begin
  with l as (select n, net, pct, net + round(net * pct / 100.0)::int as gross from unnest(p_nets, p_pcts) with ordinality u(net, pct, n))
  select jsonb_agg(jsonb_build_object('kind', 'service', 'label', 'Position ' || n, 'quantity', 1, 'amount_cents', s * gross,
           'vat_percent', pct, 'supply', case when n = 2 then 'goods' else 'general' end, 'commercial', jsonb_build_object(
             'quantity', '2', 'unit', '{"code": "hour", "label": "h"}'::jsonb, 'supply', case when n = 2 then 'goods' else 'general' end,
             'unit_price', jsonb_build_object('amount', trim_scale(net / 200.0)::text, 'basis', 'net', 'base_quantity', '1'),
             'amounts', jsonb_build_object('net_minor', (s * net)::text, 'tax_minor', (s * (gross - net))::text))) order by n),
         jsonb_agg(jsonb_build_object('percent', pct, 'gross_cents', s * gross, 'net_cents', s * net, 'vat_cents', s * (gross - net)) order by n)
    into v_lines, v_totals from l;
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, kind, issued_at, due_on, vat_totals, parties, source, service_date, credit_of_invoice_id)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(201), p_number, 't', v_lines,
          (select sum((t ->> 'gross_cents')::int) from jsonb_array_elements(v_totals) t), 'EUR', 'Atelier Plume', 'Coworkonti', 'O', 'sig', null,
          'full', '2026-12-01 23:30:00+01', '2027-01-05', v_totals,
          jsonb_build_object('seller', jsonb_build_object('name', 'Coworkonti GmbH', 'vat_id', p_vat, 'country', 'DE')), 'standalone',
          '2026-12-01', case when p_credits is not null then pg_temp.u(p_credits) end);
end $f$;
-- user n refuses the entry of invoice p_inv, told that the supplier reads it (p_reads) or not
create or replace function pg_temp.refuse(n int, p_inv int, p_reason text, p_reads boolean) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.refuse_einvoice_v1(%L, %L, %L)::text', (select i.id from public.einvoice_inbox i where i.source_invoice_id = pg_temp.u(p_inv)), p_reason, p_reads))
$f$;
-- user n opens the entry of invoice p_inv: whether it says that the supplier reads a refusal
create or replace function pg_temp.opens(n int, p_inv int) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.einvoice_inbox_entry_v1(%L) ->> ''supplier_reads_refusal''', (select i.id from public.einvoice_inbox i where i.source_invoice_id = pg_temp.u(p_inv))))
$f$;
-- user n switches telling the supplier on or off at link p_link of business p_ws
create or replace function pg_temp.switch(n int, p_on boolean, p_link int default 502, p_ws int default 102, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.set_supplier_told_of_refusals_v1(%L, %L, %L, %L) ->> ''tells_refusals''', pg_temp.u(p_ws), pg_temp.u(p_link), p_on, gen_random_uuid()), p_client)
$f$;
-- all the seller reads of invoice p_inv, without its id and the moment it was delivered
create or replace function pg_temp.reads(p_inv int, n int default 1) returns text language sql as $f$
  select pg_temp.as_user(n, format('select (to_jsonb(d) - ''invoice_id'' - ''delivered_at'')::text from public.invoice_link_deliveries_v1(%L) d where d.invoice_id = %L', pg_temp.u(101), pg_temp.u(p_inv)))
$f$;
-- what became of it, with the reason, in short
create or replace function pg_temp.became(p_inv int) returns text language sql as $f$
  select concat_ws(' ', r ->> 'state', r ->> 'refused_reason') from (select pg_temp.reads(p_inv)::jsonb as r) x
$f$;
-- a UBL file due on p_due, of the lines p_lines ("text|quantity|net"), paid to p_iban
create or replace function pg_temp.file(p_note text, p_due text, p_lines text[], p_iban text) returns text language sql as $f$
  select '<?xml version="1.0" encoding="UTF-8"?><Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"'
    || ' xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"'
    || ' xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"><cbc:DueDate>' || p_due || '</cbc:DueDate><cbc:Note>' || p_note
    || '</cbc:Note><cac:PaymentMeans><cac:PayeeFinancialAccount><cbc:ID>' || p_iban || '</cbc:ID></cac:PayeeFinancialAccount></cac:PaymentMeans>'
    || (select string_agg('<cac:InvoiceLine><cbc:InvoicedQuantity>' || split_part(l, '|', 2) || '</cbc:InvoicedQuantity><cbc:LineExtensionAmount>'
         || split_part(l, '|', 3) || '</cbc:LineExtensionAmount><cac:Item><cbc:Name>' || split_part(l, '|', 1) || '</cbc:Name></cac:Item></cac:InvoiceLine>', '' order by n)
          from unnest(p_lines) with ordinality x(l, n)) || '</Invoice>'
$f$;
-- such a file of the seller reaches business 102, compared (from the platform) or added by a person: its outcome and what its entry says differs
create or replace function pg_temp.arrives(p_number text, p_note text, p_due text, p_lines text[], p_iban text, p_compare boolean, p_net int default 10000) returns text language plpgsql as $f$
declare v record;
begin
  select * into v from public.einvoice_inbox_take(pg_temp.u(102), 'ubl', pg_temp.file(p_number || ' ' || p_note, p_due, p_lines, p_iban), jsonb_build_object('number', p_number,
    'issue_date', '2026-12-01', 'due_date', p_due, 'currency', 'EUR', 'supplier_name', 'Coworkonti GmbH', 'supplier_vat_id', 'DE123456789', 'net_cents', p_net,
    'tax_cents', p_net / 5, 'gross_cents', p_net + p_net / 5), p_compare);
  return v.outcome || coalesce(' ' || (select i.status || ' ' || i.same_number_as::text from public.einvoice_inbox i where i.id = v.inbox_id), '');
end $f$;
-- how many entries business 102 has with this number
create or replace function pg_temp.entries(p_number text) returns int language sql as $f$
  select count(*)::int from public.einvoice_inbox i where i.workspace_id = pg_temp.u(102) and i.invoice_number = p_number
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the seller (101: owner 1, member 6 who issues invoices and nothing else, admin 4 who does not), the buyer (102: owner 2, admin 3
-- who sees the finances and nothing else), a third business (103: owner 5)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'linked-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, role_permissions, feature_flags,
                               payment_instructions) values
  (pg_temp.u(101), 'Coworkonti', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered', 'DE123456789', '{"admin": [], "member": ["issueInvoices"]}',
   '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}', '{"iban": "DE89370400440532013000", "bic": "COBADEFFXXX"}'),
  (pg_temp.u(102), 'Atelier Plume', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(2), 'vat_registered', 'DE987654321', '{"admin": ["viewFinances"], "member": []}',
   '{"invoicing": true, "supplyExpenses": true, "purchases": true, "einvoiceCustomerDelivery": true}', '{}'),
  (pg_temp.u(103), 'Elsewhere', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(5), 'not_subject', '', '{}',
   '{"invoicing": true, "supplyExpenses": true, "purchases": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'), (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, true, 'active'),
  (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active');
insert into public.members (id, workspace_id, status) values
  (pg_temp.u(301), pg_temp.u(101), 'customer'), (pg_temp.u(302), pg_temp.u(101), 'customer');insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier) values
  (pg_temp.u(401), pg_temp.u(102), '1', 'Coworkonti', 'DE 123456789', 'DE123456789'), (pg_temp.u(402), pg_temp.u(102), '2', 'Coworkonti GmbH', '', ''),
  (pg_temp.u(403), pg_temp.u(102), '3', 'Papier Nord', 'DE222222222', 'DE222222222');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), pg_temp.u(102), 'confirmed', pg_temp.u(591), pg_temp.u(201), now());
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(502), pg_temp.u(102), 'supplier', pg_temp.u(401), pg_temp.u(101), 'confirmed', pg_temp.u(592), pg_temp.u(202), now());

do $do$ begin
  perform pg_temp.issue(n, 'T-' || n, '{10000}', '{20}') from generate_series(601, 616) n;
  perform pg_temp.deliver(1, n, n + 100) from generate_series(601, 604) n;
end $do$;

-- what the seller reads of an invoice that comes and is refused, with telling switched on or left as it is; everything is undone
create or replace function pg_temp.refused_with(p_on boolean) returns text language plpgsql as $f$
begin
  if p_on then perform pg_temp.switch(2, true); end if;
  perform pg_temp.deliver(1, 612, 712);
  perform pg_temp.refuse(2, 612, 'Wrong price', p_on);
  raise exception '%', coalesce(nullif(pg_temp.became(612), ''), 'nothing');
exception when raise_exception then return sqlerrm;
end $f$;
select is(array[pg_temp.refused_with(false), pg_temp.refused_with(true)], array['handed_over', 'refused Wrong price'],
  'refused is told only where the buyer allows it');

-- off, from the start: the first two compare what the seller reads of one invoice with another, which a server that tells nothing
-- passes too; the third says what is read
do $do$ begin
  perform pg_temp.refuse(2, 601, 'Ordered twice', false);
  perform pg_temp.opens(2, 602);
end $do$;
select is(pg_temp.reads(601), pg_temp.reads(603), 'off, refused reads like one nobody opened');
select is(pg_temp.reads(602), pg_temp.reads(603), 'and so does one that was opened');
select is(pg_temp.reads(603), jsonb_build_object('business', 'Atelier Plume', 'business_id', pg_temp.u(102), 'state', 'handed_over', 'refused_on', null,
  'refused_reason', null)::text, 'each of them was handed over, and that is all');
select is((select status || ' ' || reject_reason from public.einvoice_inbox where source_invoice_id = pg_temp.u(601)), 'rejected Ordered twice', 'the refusal itself stands at the buyer');
select is((select to_jsonb(l) -> 'tells_refusals_since' from public.party_links l where l.id = pg_temp.u(502)), 'null'::jsonb, 'a link tells nothing from the start');

-- who sets it
select is(pg_temp.switch(3, true), 'ERR DKN01', 'whoever only reads the finances does not set it');
select is(pg_temp.switch(1, true), 'ERR DKN01', 'nor does the seller');
select is(pg_temp.switch(5, true), 'ERR DKN01', 'nor a third business');
select is(pg_temp.switch(5, true, 502, 103), 'ERR DKQ01', 'whose own links do not include this one');
select is(pg_temp.switch(2, true, 502, 102, true), 'ERR DKN01', 'nor an assistant');
select is(pg_temp.switch(2, null), 'ERR DKQ06', 'on or off has to be said');

-- on, a day later
update public.invoice_link_deliveries set delivered_at = delivered_at - interval '1 day';
select is(pg_temp.switch(2, true), 'true', 'whoever answers the inbox of bills switches it on');
select is(pg_temp.as_user(2, format('select string_agg((l -> ''tells_refusals'')::text || (l -> ''can_tell_refusals'')::text, '','') from jsonb_array_elements(public.party_links_v1(%L, ''supplier'')) l', pg_temp.u(102))),
  'truetrue', 'and reads it at the link');
select ok(pg_temp.as_user(1, format('select public.billing_party_links_v1(%L)::text', pg_temp.u(101))) !~ 'tells_refusals', 'the seller''s own link does not say it');
select is(pg_temp.became(601), 'handed_over', 'a refusal of before is not told');
select is(pg_temp.reads(602) = pg_temp.reads(603) and pg_temp.reads(601) = pg_temp.reads(603), true, 'nothing of before can be told apart');
do $do$ begin perform pg_temp.deliver(1, n, n + 100) from generate_series(605, 611) n; end $do$;
select is(pg_temp.became(605), 'unopened', 'one that comes now reads as opened by nobody yet');
select is(pg_temp.opens(3, 605), 'true', 'the entry says that the supplier reads a refusal');
select is(pg_temp.became(605), 'handed_over', 'opened, it was handed over');
select is(pg_temp.refuse(2, 605, 'Wrong price', false), 'ERR DK409', 'a person who was not told that the supplier reads it refuses nothing');
select is(pg_temp.became(605), 'handed_over', 'and nothing was told');
select is(pg_temp.refuse(3, 605, 'Wrong price', true), 'ERR DKN01', 'nor does whoever only reads the finances');
select is(pg_temp.refuse(2, 605, '  <b>Wrong price</b> & "late"  ', true), '{"supplier_reads": true}', 'refused, and the supplier reads it');
select is(pg_temp.reads(605), jsonb_build_object('business', 'Atelier Plume', 'business_id', pg_temp.u(102), 'state', 'refused',
  'refused_on', (now() at time zone 'Europe/Berlin')::date, 'refused_reason', '<b>Wrong price</b> & "late"')::text, 'the seller reads the day and the reason as it was typed, and nothing else');
select is((select count(*)::int from public.invoice_link_deliveries d where to_jsonb(d)::text ~ any (array[pg_temp.u(2)::text, pg_temp.u(202)::text])), 0, 'no row of the seller names who refused');
select is(pg_temp.refuse(2, 605, 'Again', true), 'ERR DKD01', 'a refusal is final');
select is(pg_temp.refuse(2, 606, repeat('x', 501), true), 'ERR P0001', 'a reason has at most 500 characters');
select is(pg_temp.refuse(2, 606, '   ', true), 'ERR P0001', 'and is not empty');
select is(pg_temp.became(606), 'unopened', 'a refusal that failed told nothing');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''Internal'')::text', (select id from public.einvoice_inbox where source_invoice_id = pg_temp.u(607)))), '', 'an app of before refuses');
select is(pg_temp.became(607), 'handed_over', 'which is not told, as nobody was told that the supplier reads it');

-- who reads it
select is(pg_temp.reads(605, 6), pg_temp.reads(605), 'a member who issues invoices reads it');
select is(pg_temp.reads(605, 4), 'ERR DKN01', 'a member without that right reads nothing');
select is(pg_temp.reads(605, 5), 'ERR DKN01', 'a third business reads nothing');
select is(pg_temp.as_user(1, 'select count(*)::text from public.invoice_link_deliveries'), 'ERR 42501', 'and nobody reads the table');

-- off again, and on again
select is(pg_temp.switch(2, false), 'false', 'it is switched off');
select is(pg_temp.became(605), 'refused <b>Wrong price</b> & "late"', 'what was told stays');
select is(pg_temp.became(606), 'handed_over', 'whether one was opened is told no more');
select is(pg_temp.opens(2, 608), 'false', 'the entry says that the supplier does not read it');
select is(pg_temp.refuse(2, 608, 'Silent', false), '{"supplier_reads": false}', 'one is refused silently');
select is(pg_temp.reads(608), pg_temp.reads(609), 'and reads like one nobody opened');
update public.invoice_link_deliveries set delivered_at = delivered_at - interval '1 day';
do $do$ begin perform pg_temp.switch(2, true); end $do$;
select is(pg_temp.became(608) || ' ' || pg_temp.became(609), 'handed_over handed_over', 'on again tells nothing of the time between');

-- the end of a link
update public.billing_party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(501);
select is(pg_temp.opens(2, 609), 'false', 'a link the seller ended tells nothing new');
update public.billing_party_links set state = 'confirmed', revoked_at = null where id = pg_temp.u(501);
update public.party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(502);
select is(pg_temp.refuse(2, 610, 'After the end', false), '{"supplier_reads": false}', 'nor does one the buyer ended');
select is(pg_temp.became(610) || ' ' || pg_temp.became(605), 'handed_over refused <b>Wrong price</b> & "late"', 'what was told before stays');
select is(pg_temp.switch(2, false), 'false', 'it can be switched off after the end');
select is(pg_temp.switch(2, true), 'ERR DKQ22', 'and not on');
update public.party_links set state = 'confirmed', revoked_at = null where id = pg_temp.u(502);

-- one number twice: the first copy, then the same with one thing changed each time
select is(pg_temp.arrives('C-1', 'first', '2027-01-03', '{Chair|2|60.00,Table|1|40.00}', 'DE89370400440532013000', true), 'stored', 'the first copy comes in');
select is(pg_temp.arrives('C-1', 'same', '2027-01-03', '{Table|1|40.00,Chair|2.0|60.00}', 'DE89 3704 0044 0532 0130 00', true), 'already_here', 'one that is equal in everything is put aside');
select is(pg_temp.arrives('C-1', 'due', '2027-02-03', '{Chair|2|60.00,Table|1|40.00}', 'DE89370400440532013000', true),
  'stored received {"differs": ["due_date"], "due_date": "2027-01-03", "issue_date": "2026-12-01"}', 'another due date stays with a person');
select is(pg_temp.arrives('C-2', 'first', '2027-01-03', '{Chair|2|60.00,Table|1|40.00}', 'DE89370400440532013000', true), 'stored', 'a second number');
select is(pg_temp.arrives('C-2', 'lines', '2027-01-03', '{Chair|3|60.00,Table|1|40.00}', 'DE89370400440532013000', true),
  'stored received {"differs": ["lines"], "due_date": "2027-01-03", "issue_date": "2026-12-01"}', 'other lines do too');
select is(pg_temp.arrives('C-3', 'first', '2027-01-03', '{Chair|2|60.00,Table|1|40.00}', 'DE89370400440532013000', true), 'stored', 'a third number');
select is(pg_temp.arrives('C-3', 'bank', '2027-01-03', '{Chair|2|60.00,Table|1|40.00}', 'FR7630006000011234567890189', true),
  'stored received {"differs": ["pay_to"], "due_date": "2027-01-03", "issue_date": "2026-12-01"}', 'and so does another account');
select is(pg_temp.arrives('C-4', 'first', '2027-01-03', '{Chair|2|60.00}', 'DE89370400440532013000', true, 6000), 'stored', 'a fourth number');
select is(pg_temp.arrives('C-4', 'text', '2027-01-03', '{Stool|2|60.00}', 'DE89370400440532013000', false, 6000),
  'stored received {"differs": ["lines"], "due_date": "2027-01-03", "issue_date": "2026-12-01"}', 'a file a person adds names another text of a line');

-- the delivery of a linked business and its file
do $do$ begin perform pg_temp.deliver(1, n, n + 100) from generate_series(612, 614) n; end $do$;
select is(pg_temp.arrives('T-612', 'original', '2027-01-05', '{Position 1|2|100.00}', 'DE89370400440532013000', true), 'stored', 'the file of a delivered invoice');
select is(pg_temp.entries('T-612'), 1, 'is its original, in one entry');
select is(pg_temp.arrives('T-613', 'later', '2027-02-05', '{Position 1|2|100.00}', 'DE89370400440532013000', true),
  'stored received {"differs": ["due_date"], "due_date": "2027-01-05", "issue_date": "2026-12-01"}', 'a file with another due date');
select is(pg_temp.arrives('T-614', 'lines', '2027-01-05', '{Position 1|2|50.00,Position 2|1|50.00}', 'DE89370400440532013000', true),
  'stored received {"differs": ["lines"], "due_date": "2027-01-05", "issue_date": "2026-12-01"}', 'or other lines gets its own');
do $do$ begin
  perform pg_temp.arrives('T-615', 'before', '2027-02-05', '{Position 1|2|100.00}', 'DE89370400440532013000', true);
  perform pg_temp.arrives('T-616', 'before', '2027-01-05', '{Position 1|2|100.00}', 'DE89370400440532013000', true);
  perform pg_temp.deliver(1, n, n + 100) from generate_series(615, 616) n;
end $do$;
select is((select same_number_as::text from public.einvoice_inbox where source_invoice_id = pg_temp.u(615)),
  '{"differs": ["due_date"], "due_date": "2027-02-05", "issue_date": "2026-12-01"}', 'so does a delivery after a file with another due date');
select is(pg_temp.entries('T-616'), 1, 'and one that is the same joins the file');
select is((select array_to_string(check_reasons, ',') from public.einvoice_inbox where source_invoice_id = pg_temp.u(615)), 'same_number', 'the number is said as before');

select * from finish();
rollback;
