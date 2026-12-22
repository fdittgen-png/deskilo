-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order for someone met once (1253). A draft saved with a party in place of a customer makes a billing customer
-- marked one-time, named by the order; the same request asked again answers the same customer and the same order. A
-- second order naming that customer is refused. Until the first confirmation a save of the draft edits the same party;
-- from then on the order may no longer change it, and what the confirmation froze does not move when the customer is
-- edited by its own rules. With the feature off the party is refused, and another business reads and names nothing of
-- it. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508970' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
create function pg_temp.refusal(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then substr(p_answer, 5) else 'ok' end
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'onetime' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
-- 101 has one-time customers on; 102 (another owner) has sales orders on and one-time customers off
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'One-time 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "oneTimeCustomers": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas'),
       (pg_temp.u(102), 'Other 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(102), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

create function pg_temp.lines() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '24',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
-- user n saves in business ws the draft of order p_o (null: a new order) at version p_v, for the customer p_c or the
-- one-time party p_party under the request p_req
create function pg_temp.save(n int, ws int, p_o uuid, p_v int, p_c uuid, p_party jsonb, p_req uuid) returns text
language sql as $$
  select pg_temp.run_as(n, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, 'PO-1', 'Counter sale', %L::jsonb, null, %L::jsonb, %L)::text$s$,
    pg_temp.u(ws), p_o, p_v, p_c, pg_temp.lines(), p_party, p_req))
$$;
create function pg_temp.subject(p_o uuid) returns uuid language sql as $$
  select subject_member_id from public.customer_orders where id = p_o
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── OT-1: the order makes its customer, once per request ──
select set_config('t.first', pg_temp.save(1, 101, null, null, null,
  '{"first_name": "Jeanne", "last_name": "Martin", "city": "Sète", "country_code": "fr"}', pg_temp.u(901)), false);
select ok(current_setting('t.first') like '{%', 'a draft is saved with a party in place of a customer');
select set_config('t.order', current_setting('t.first')::jsonb ->> 'order_id', false);
select set_config('t.member', pg_temp.subject(current_setting('t.order')::uuid)::text, false);
select is((select status || '|' || one_time::text from public.members where id = current_setting('t.member')::uuid),
  'customer|true', 'the order names a billing customer marked one-time');
select is((select last_name || '|' || city || '|' || country_code from public.billing_parties
            where member_id = current_setting('t.member')::uuid), 'Martin|Sète|FR',
  'the customer is billed under the party the order was given, cleaned as every party is');
select is(pg_temp.save(1, 101, null, null, null,
  '{"first_name": "Jeanne", "last_name": "Martin", "city": "Sète", "country_code": "fr"}', pg_temp.u(901))::jsonb ->> 'order_id',
  current_setting('t.order'), 'the same request asked again answers the same order');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101) and status = 'customer'), 1,
  'and makes no second customer');
select is(pg_temp.code(pg_temp.save(1, 101, null, null, null, '{"last_name": "Other"}', pg_temp.u(901))), 'DKG30',
  'the same request with another party is refused');
select is(pg_temp.code(pg_temp.save(1, 101, null, null, null, '{"last_name": "Dupont"}', null)), 'DKG11',
  'a save that makes a customer needs its request id');
select is(pg_temp.code(pg_temp.save(1, 101, null, null, null, '{"city": "Sète"}', pg_temp.u(902))), 'DKU03',
  'a party needs a name or a company, as every billing customer does');
select is(pg_temp.save(1, 101, null, null, null, '{"last_name": "Leroy"}', pg_temp.u(903)) like '{%', true,
  'a family name alone is enough for a counter sale');
select is(pg_temp.refusal(pg_temp.save(1, 101, null, null, null, '"Leroy"', pg_temp.u(904))), 'DKQ06 one_time_party',
  'a party that is no object is refused');

-- ── OT-3: one order per one-time customer ──
select is(pg_temp.refusal(pg_temp.save(1, 101, null, null, current_setting('t.member')::uuid, null, null)),
  'DKQ03 one_time_customer', 'a second order naming the one-time customer is refused');
select is(pg_temp.refusal(pg_temp.save(1, 101, null, null, current_setting('t.member')::uuid, '{"last_name": "X"}',
  pg_temp.u(905))), 'DKQ06 one_time_party', 'a party sent beside a customer is refused');

-- ── OT-4: the draft edits its party; the confirmation ends that ──
select is(pg_temp.code(pg_temp.save(1, 101, current_setting('t.order')::uuid, 1, null,
  '{"first_name": "Jeanne", "last_name": "Martin-Roux", "street": "2 quai d''Alger"}', null)), 'ok',
  'a save of the draft sends the party alone');
select is((select last_name || '|' || street || '|' || city from public.billing_parties
            where member_id = current_setting('t.member')::uuid), 'Martin-Roux|2 quai d''Alger|Sète',
  'and edits the same customer''s party: the fields sent, the others kept');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101) and status = 'customer'), 2,
  'no customer was made by the edit (the two are Martin-Roux and Leroy)');
select is(pg_temp.code(pg_temp.save(1, 101, current_setting('t.order')::uuid, 2, null,
  '{"first_name": "", "last_name": ""}', null)), 'DKU03', 'an edit that leaves no name is refused');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 2)::text',
  pg_temp.u(101), current_setting('t.order')))), 'ok', 'the order is confirmed');
select set_config('t.frozen', (select frozen::text || content_digest from public.customer_order_revisions
                                 where order_id = current_setting('t.order')::uuid and revision = 1), false);
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('t.order')))), 'ok', 'an amendment opens');
select is(pg_temp.refusal(pg_temp.save(1, 101, current_setting('t.order')::uuid, 1, current_setting('t.member')::uuid,
  '{"last_name": "Later"}', null)), 'DKQ03 one_time_customer',
  'once confirmed, the order no longer changes its customer''s party');
select is(pg_temp.code(pg_temp.run_as(1, format(
  $s$select public.billing_party_save_v1(%L, %L, '{"last_name": "Renamed"}'::jsonb)::text$s$,
  pg_temp.u(101), current_setting('t.member')))), 'ok', 'the customer is edited by its own rules');
select is((select frozen::text || content_digest from public.customer_order_revisions
            where order_id = current_setting('t.order')::uuid and revision = 1), current_setting('t.frozen'),
  'what the confirmation froze is unchanged by the later edit');

-- ── OT-8: the feature off, and another business ──
select is(pg_temp.refusal(pg_temp.save(2, 102, null, null, null, '{"last_name": "Blanc"}', pg_temp.u(906))), 'DKQ10',
  'with one-time customers off the party is refused');
select is(pg_temp.code(pg_temp.save(2, 102, null, null, current_setting('t.member')::uuid, null, null)), 'DKI01',
  'another business cannot name the one-time customer');
select is(pg_temp.code(pg_temp.run_as(2, format('select public.billing_customers_v1(%L, true)::text', pg_temp.u(101)))),
  'DKN01', 'nor read it in the first business''s list');

select * from finish();
rollback;
