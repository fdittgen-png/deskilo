-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An invoice goes to the business it was made out to. A customer linked with two businesses: nothing goes before one is
-- chosen. The first delivery decides for the invoice and its credit notes, also after that link has ended. A live business and
-- a test business exchange neither an invoice nor an order. Rolled back.
begin;
select plan(57);

create or replace function pg_temp.u(n int) returns uuid language sql immutable strict as $f$
  select format('00000000-0000-4000-8014-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as user n: its answer, or ERR and the code
create or replace function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
-- the seller delivers invoice p_inv, to business p_to when one is chosen
create or replace function pg_temp.deliver(p_inv int, p_req int, p_to int default null) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.deliver_linked_invoice_v1(p_invoice_id => %L, p_request_id => %L%s)::text', pg_temp.u(p_inv),
    pg_temp.u(p_req), case when p_to is null then '' else format(', p_business_id => %L', pg_temp.u(p_to)) end))
$f$;
create or replace function pg_temp.not_delivered(p_reason text, p_more jsonb default '{}') returns text language sql as $f$
  select (jsonb_build_object('state', 'not_delivered', 'reason', p_reason) || p_more)::text
$f$;
-- the numbers in the inboxes of the other businesses: 102: F-1 F-2 | 103: F-3
create or replace function pg_temp.arrived() returns text language sql as $f$
  select coalesce(string_agg(b.n || ': ' || b.numbers, ' | ' order by b.n), '') from (
    select right(i.workspace_id::text, 3) as n, string_agg(i.invoice_number, ' ' order by i.invoice_number collate "C") as numbers
      from public.einvoice_inbox i where i.workspace_id in (select pg_temp.u(g) from generate_series(101, 109) g) group by 1) b
$f$;
-- an issued invoice of business 101 to a member, or the credit note of invoice p_credits
create or replace function pg_temp.issue(p_id int, p_number text, p_member int, p_credits int default null) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, kind, issued_at, due_on, vat_totals, parties, source, service_date, credit_of_invoice_id)
  select pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(201), p_number, 't',
         jsonb_build_array(jsonb_build_object('kind', 'service', 'label', 'A', 'quantity', 1, 'amount_cents', s * 12000, 'vat_percent', 20)), s * 12000,
         'EUR', 'Plume', 'Coworkonti', 'O', 'sig', null, 'full', '2026-12-01 12:00+01', '2027-01-05',
         jsonb_build_array(jsonb_build_object('percent', 20, 'net_cents', s * 10000, 'vat_cents', s * 2000, 'gross_cents', s * 12000)),
         '{"seller": {"name": "Coworkonti", "vat_id": "DE123456789"}}', 'standalone', '2026-12-01', pg_temp.u(p_credits)
    from (select case when p_credits is null then 1 else -1 end as s) x
$f$;
-- customer p_member of 101 and business p_to are linked both ways from now on; the link of the customer is p_id
create or replace function pg_temp.link(p_id int, p_member int, p_to int) returns void language plpgsql as $f$
begin
  insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(p_to), 'confirmed', gen_random_uuid(), pg_temp.u(201), now());
  if not exists (select 1 from public.party_links l where l.workspace_id = pg_temp.u(p_to) and l.target_workspace_id = pg_temp.u(101)
                    and l.state = 'confirmed') then
    insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
    values (pg_temp.u(p_to), 'supplier', pg_temp.u(p_to + 300), pg_temp.u(101), 'confirmed', gen_random_uuid(), pg_temp.u(p_to + 100), now());
  end if;
end $f$;
-- the seller ends the link p_id
create or replace function pg_temp.unlink(p_id int) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L) ->> ''state''', pg_temp.u(p_id)))
$f$;
-- why seller and buyer exchange no order, by the check every order asks
create or replace function pg_temp.order_refusal(p_seller int, p_buyer int) returns text language plpgsql as $f$
declare v_detail text;
begin
  perform * from public.interworkspace_pair(pg_temp.u(p_seller), pg_temp.u(p_buyer), false);
  return 'none';
exception when sqlstate 'DKQ22' then
  get stacked diagnostics v_detail = pg_exception_detail;
  return v_detail;
end $f$;
create or replace function pg_temp.environment(p_business int, p_environment text) returns void language sql as $f$
  update public.workspaces set environment = p_environment where id = pg_temp.u(p_business)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the seller 101 and four businesses that take invoices: 102 Plume Studio, 103 Plume Verlag, 104 Elsewhere (linked with nobody), 105 Papier Nord
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'route-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, environment, feature_flags)
select pg_temp.u(100 + n), (array['Coworkonti', 'Plume Studio', 'Plume Verlag', 'Elsewhere', 'Papier Nord'])[n], 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(n),
       'vat_registered', 'DE' || (123456788 + n), 'prod',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "supplyExpenses": true, "purchases": true}'
  from generate_series(1, 5) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active' from generate_series(1, 5) n;
insert into public.members (id, workspace_id, status)
select pg_temp.u(n), pg_temp.u(101), 'customer' from generate_series(301, 306) n;
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier)
select pg_temp.u(400 + n), pg_temp.u(100 + n), '1', 'Coworkonti', 'DE123456789', 'DE123456789' from generate_series(2, 5) n;

-- two links of one customer: nothing goes before one is chosen, and the credit note follows its invoice
do $do$ begin
  perform pg_temp.link(501, 301, 102);
  perform pg_temp.link(502, 301, 103);
  perform pg_temp.issue(601, 'F-1', 301);
  perform pg_temp.issue(602, 'C-1', 301, 601);
  perform pg_temp.issue(603, 'F-2', 301);
  perform pg_temp.issue(604, 'C-2', 301, 603);
  perform pg_temp.issue(605, 'C-3', 301, 603);
end $do$;
select is(pg_temp.deliver(601, 701), pg_temp.not_delivered('choose'), 'two links and no choice: the answer asks for one');
select is(pg_temp.arrived(), '', 'and nothing went to either');
select is((select count(*)::int from public.invoice_link_deliveries where workspace_id = pg_temp.u(101)), 0, 'nor is a delivery kept');
select is(pg_temp.deliver(601, 701, 104), pg_temp.not_delivered('no_link'), 'a business the customer is not linked with cannot be chosen');
select is(pg_temp.deliver(601, 701, 199), pg_temp.not_delivered('no_link'), 'an unknown one gives the same answer');
select is(pg_temp.deliver(601, 701, 103), '{"state": "delivered"}', 'the chosen business gets it');
select is(pg_temp.arrived(), '103: F-1', 'and only that one');
select is(pg_temp.deliver(601, 702), '{"state": "delivered"}', 'sent again nothing is asked: it is delivered');
select is(pg_temp.deliver(601, 702, 103), '{"state": "delivered"}', 'nor is it when the same business is chosen again');
select is(pg_temp.deliver(601, 703, 102), pg_temp.not_delivered('other_business', '{"business": "Plume Verlag"}'), 'the other business is refused, with the name of the first');
select is(pg_temp.deliver(602, 704, 102), pg_temp.not_delivered('other_business', '{"business": "Plume Verlag"}'), 'so it is for the credit note');
select is(pg_temp.deliver(602, 704), '{"state": "delivered"}', 'the credit note follows its invoice without a question');
select is(pg_temp.arrived(), '103: C-1 F-1', 'to the business that has the invoice');
select is(pg_temp.deliver(604, 705), pg_temp.not_delivered('choose'), 'a credit note whose invoice went nowhere asks as well');
select is(pg_temp.deliver(604, 705, 102), '{"state": "delivered"}', 'and decides');
select is(pg_temp.deliver(603, 706, 103), pg_temp.not_delivered('other_business', '{"business": "Plume Studio"}'), 'for its invoice');
select is(pg_temp.deliver(603, 706), '{"state": "delivered"}', 'which follows it');
select is(pg_temp.deliver(605, 707), '{"state": "delivered"}', 'with every further credit note');
select is(pg_temp.arrived(), '102: C-2 C-3 F-2 | 103: C-1 F-1', 'each family is in one place');

-- one link: nothing is asked
do $do$ begin
  perform pg_temp.link(503, 302, 105);
  perform pg_temp.issue(610, 'P-1', 302);
  perform pg_temp.issue(611, 'P-2', 302);
  perform pg_temp.issue(612, 'P-3', 302, 610);
end $do$;
select is(pg_temp.deliver(610, 710), '{"state": "delivered"}', 'one link asks nothing');
select is(pg_temp.deliver(611, 711, 105), '{"state": "delivered"}', 'and takes the business named');

-- a link ended and made again with the same business
select is(pg_temp.unlink(503), 'revoked', 'the seller ends the link');
select is(pg_temp.deliver(612, 712), pg_temp.not_delivered('no_link', '{"ended_with": "Papier Nord"}'), 'the credit note says that the link has ended, and with whom');
select is(pg_temp.deliver(610, 713), '{"state": "delivered"}', 'what was delivered stays delivered');
do $do$ begin perform pg_temp.link(504, 302, 105); end $do$;
select is(pg_temp.deliver(610, 714), '{"state": "delivered"}', 'with a new link to the same business it still is');
select is((select count(*)::int from public.invoice_link_deliveries where invoice_id = pg_temp.u(610)), 1, 'and it was delivered once');
select is(pg_temp.deliver(612, 712), '{"state": "delivered"}', 'the credit note goes where its invoice is');
select is((select count(*)::int from public.einvoice_inbox where workspace_id = pg_temp.u(105)), 3, 'one entry each');

-- a link ended, and another business linked instead
do $do$ begin
  perform pg_temp.link(505, 303, 102);
  perform pg_temp.issue(620, 'E-1', 303);
  perform pg_temp.issue(621, 'E-2', 303, 620);
  perform pg_temp.issue(622, 'E-3', 303);
end $do$;
select is(pg_temp.deliver(620, 720), '{"state": "delivered"}', 'an invoice goes to the only business linked');
select is(pg_temp.unlink(505), 'revoked', 'that link ends');
do $do$ begin perform pg_temp.link(506, 303, 104); end $do$;
select is(pg_temp.deliver(620, 721), '{"state": "delivered"}', 'the invoice is delivered');
select is(pg_temp.deliver(620, 721, 104), pg_temp.not_delivered('other_business', '{"business": "Plume Studio"}'), 'and goes to no business linked later');
select is(pg_temp.deliver(621, 722), pg_temp.not_delivered('no_link', '{"ended_with": "Plume Studio"}'), 'nor does its credit note');
select is(pg_temp.deliver(621, 722, 104), pg_temp.not_delivered('other_business', '{"business": "Plume Studio"}'), 'chosen or not');
select is(pg_temp.deliver(622, 723), '{"state": "delivered"}', 'a new invoice goes to the business linked now');
select is((select string_agg(i.invoice_number, ' ') from public.einvoice_inbox i where i.workspace_id = pg_temp.u(104)), 'E-3', 'which has that one alone');

-- invoices delivered before the first delivery decided
do $do$ begin
  perform pg_temp.link(507, 304, 102);
  perform pg_temp.link(508, 304, 103);
  perform pg_temp.issue(630, 'O-1', 304);
  perform pg_temp.issue(631, 'O-2', 304, 630);
  perform pg_temp.issue(632, 'O-3', 304);
  perform pg_temp.issue(633, 'O-4', 304, 632);
  insert into public.invoice_link_deliveries (workspace_id, invoice_id, link_id, target_workspace_id, request_id, delivered_at) values
    (pg_temp.u(101), pg_temp.u(630), pg_temp.u(507), pg_temp.u(102), pg_temp.u(730), '2026-12-02 10:00+01'),
    (pg_temp.u(101), pg_temp.u(630), pg_temp.u(508), pg_temp.u(103), pg_temp.u(731), '2026-12-01 10:00+01'),
    -- the business it went to is not known any more
    (pg_temp.u(101), pg_temp.u(632), pg_temp.u(599), null, pg_temp.u(732), '2026-12-01 10:00+01');
end $do$;
select is(pg_temp.deliver(631, 733), '{"state": "delivered"}', 'of an invoice that went to two places the first counts');
select is((select right(i.workspace_id::text, 3) from public.einvoice_inbox i where i.invoice_number = 'O-2' and i.source_invoice_id = pg_temp.u(631)), '103', 'its credit note goes there');
select is((select count(*)::int from public.invoice_link_deliveries where invoice_id = pg_temp.u(630)), 2, 'and nothing is taken back');
select is(pg_temp.deliver(633, 734), pg_temp.not_delivered('no_link', '{"ended_with": "Plume"}'), 'a business that is gone is named as the invoice names it, and none takes its place');

-- what the seller reads: where each invoice went first, and when
select is(pg_temp.as_user(1, format('select string_agg(right(d.business_id::text, 3) || '' '' || d.business || '' '' || (d.delivered_at at time zone ''Europe/Berlin'')::date, '''')
            from public.invoice_link_deliveries_v1(%L) d where d.invoice_id = %L', pg_temp.u(101), pg_temp.u(630))),
          '103 Plume Verlag 2026-12-01', 'the first business, by name, and its day');
select is(pg_temp.as_user(1, format('select d.business from public.invoice_link_deliveries_v1(%L) d where d.invoice_id = %L', pg_temp.u(101), pg_temp.u(620))),
          'Plume Studio', 'also when the link has ended');
select is(pg_temp.as_user(1, format('select d.business from public.invoice_link_deliveries_v1(%L) d where d.invoice_id = %L', pg_temp.u(101), pg_temp.u(632))),
          'Plume', 'one that is gone by the name on the invoice');
select is(pg_temp.as_user(2, format('select count(*)::text from public.invoice_link_deliveries_v1(%L)', pg_temp.u(101))), 'ERR DKN01', 'the other business does not read it');

-- live and test, in both directions
do $do$ begin
  perform pg_temp.link(509, 305, 105);
  perform pg_temp.issue(n, 'T-' || n, 305) from generate_series(640, 642) n;
  perform pg_temp.environment(105, 'dev');
end $do$;
select is(pg_temp.deliver(640, 740), pg_temp.not_delivered('copy'), 'a live business delivers nothing to a test business');
select is(pg_temp.order_refusal(101, 105), 'copy', 'and exchanges no order with it');
do $do$ begin perform pg_temp.environment(105, 'prod'); perform pg_temp.environment(101, 'dev'); end $do$;
select is(pg_temp.deliver(640, 740), pg_temp.not_delivered('copy'), 'nor a test business to a live one');
select is(pg_temp.order_refusal(101, 105), 'copy', 'nor an order');
select is((select count(*)::int from public.einvoice_inbox where workspace_id = pg_temp.u(105) and invoice_number like 'T-%'), 0, 'nothing arrived');
do $do$ begin perform pg_temp.environment(105, 'dev'); end $do$;
select is(pg_temp.deliver(640, 740), '{"state": "delivered"}', 'two test businesses do');
select is(pg_temp.order_refusal(101, 105), 'feature', 'and are asked for their settings next');
do $do$ begin perform pg_temp.environment(105, 'prod'); perform pg_temp.environment(101, 'prod'); end $do$;
select is(pg_temp.deliver(641, 741), '{"state": "delivered"}', 'and two live ones');

-- the other business ends its side
do $do$ begin
  perform pg_temp.issue(643, 'T-643', 305, 641);
  update public.party_links set state = 'revoked', revoked_at = now() where workspace_id = pg_temp.u(105) and target_workspace_id = pg_temp.u(101);
end $do$;
select is(pg_temp.deliver(643, 743), pg_temp.not_delivered('no_link', '{"ended_with": "Papier Nord"}'), 'a link the other business ended is named as well');
select is(pg_temp.deliver(642, 742), pg_temp.not_delivered('no_link'), 'an invoice that went nowhere names nobody');

-- no way in but the functions
select is(pg_temp.as_user(1, format('select public.businesses_share_environment(%L, %L)::text', pg_temp.u(101), pg_temp.u(105))), 'ERR 42501', 'nobody asks what kind another business is');
select ok(not has_function_privilege('anon', 'public.deliver_linked_invoice_v1(uuid, uuid, uuid)', 'execute')
      and not has_function_privilege('anon', 'public.invoice_link_deliveries_v1(uuid)', 'execute'), 'a guest delivers and reads nothing');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'deliver_linked_invoice_v1'), 1, 'there is one way to deliver');

select * from finish();
rollback;
