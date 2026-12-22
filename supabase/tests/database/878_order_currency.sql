-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order states its currency (1243): the header key `currency` of each revision, written by every save, the
-- business's currency when none is sent. The order's JSON says it on every revision, and the confirmation freezes it in
-- the header and in the totals, which are then in that currency. An order never confirmed is in the business's
-- currency whatever the save sends (1261); an unknown code and a line naming a currency of its own are refused. The
-- currency follows the business's while the order was never confirmed and is fixed from the first confirmation on, also
-- in an amended draft.
-- Rolled back.
begin;
select plan(23);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00050783' || lpad(n::text, 4, '0'))::uuid;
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
-- the code and the detail of a refusal, 'ok' for an answer
create function pg_temp.refusal(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then substr(p_answer, 5) else 'ok' end
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordercurrency' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
-- 1 owner and issuer of the business; 3 its customer. The business has issued nothing, so its currency may still change.
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order currency 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- one line, with the keys of [p_extra] added (a line's own currency among them)
create function pg_temp.lines(p_extra jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '20',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')) || p_extra)
$$;
-- saves the draft of order p_o (null: a new order) at version p_v with header p_h and the lines p_l, as the issuer
create function pg_temp.save(p_o uuid, p_v int, p_h jsonb, p_l jsonb default null) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', 'Aprons', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_o, p_v, pg_temp.u(203), coalesce(p_l, pg_temp.lines()), p_h))
$$;
create function pg_temp.order_of(p_answer text) returns uuid language sql immutable as $$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'order_id')::uuid end
$$;
create function pg_temp.confirm(p_o uuid, p_rev int, p_v int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text',
    pg_temp.u(101), p_o, p_rev, p_v))
$$;
-- the order as its reader answers it to the issuer
create function pg_temp.read(p_o uuid) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb
$$;
-- the currency key of revision p_rev's header, as stored
create function pg_temp.stored(p_o uuid, p_rev int) returns text language sql stable as $$
  select header ->> 'currency' from public.customer_order_revisions where order_id = p_o and revision = p_rev
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── U1: a new order is in the business's currency, in its header, its JSON and its frozen totals ──
select set_config('o.a', pg_temp.order_of(pg_temp.save(null, null, null))::text, false);
select is(pg_temp.stored(current_setting('o.a')::uuid, 1), 'EUR',
  'a new order saved without a currency stores the business''s currency in its header');
select is(pg_temp.read(current_setting('o.a')::uuid) #>> '{revisions,0,currency}', 'EUR', 'its JSON says EUR');
select is(pg_temp.code(pg_temp.confirm(current_setting('o.a')::uuid, 1, 1)), 'ok', 'fixture: the order is confirmed');
select is((select (frozen #>> '{header,currency}') || '|' || (frozen #>> '{totals,currency}')
             from public.customer_order_revisions where order_id = current_setting('o.a')::uuid and revision = 1),
  'EUR|EUR', 'the confirmation freezes the currency in the header and the totals are in it');
select is(pg_temp.read(current_setting('o.a')::uuid) #>> '{revisions,0,currency}', 'EUR',
  'the confirmed revision''s JSON says EUR');
select is(pg_temp.code(pg_temp.save(null, null, '{"currency": "EUR"}')), 'ok',
  'a new order sending the business''s currency: accepted');

-- ── U2: another currency is the business's; an unknown code and a line's own currency are refused ──
select is((select a::jsonb ->> 'currency' from (select pg_temp.save(null, null, '{"currency": "USD"}') a) s
             where a like '{%'), 'EUR',
  'another currency than the business''s, on an order never confirmed: the business''s is taken (1261)');
select is(pg_temp.refusal(pg_temp.save(null, null, '{"currency": "QQQ"}')), 'DKQ06 currency',
  'a code the currency reference does not hold: refused');
select is(pg_temp.refusal(pg_temp.save(null, null, '{"currency": "eur"}')), 'DKQ06 currency',
  'a code not written as the reference writes it: refused');
select is(pg_temp.refusal(pg_temp.save(null, null, '{"currency": 978}')), 'DKQ06 currency',
  'a currency that is no text: refused');
select is(pg_temp.refusal(pg_temp.save(null, null, null, pg_temp.lines('{"currency": "EUR"}'))), 'DKQ06 line_1_currency',
  'a line naming a currency of its own: refused, even the order''s');

-- ── U3: the currency changes in a draft never confirmed, and is fixed from the first confirmation on ──
select set_config('o.b', pg_temp.order_of(pg_temp.save(null, null, null))::text, false);
-- the business has issued nothing, so its currency may still change; an order of it may then follow
update public.workspaces set currency_code = 'CHF' where id = pg_temp.u(101);
select is(pg_temp.code(pg_temp.save(current_setting('o.b')::uuid, 1, '{"currency": "EUR"}')), 'ok',
  'a draft never confirmed sending a currency the business no longer has: saved in the business''s (1261)');
select is(pg_temp.code(pg_temp.save(current_setting('o.b')::uuid, 2, '{"currency": "CHF"}')), 'ok',
  'the currency changed in the first draft: accepted');
select is(pg_temp.stored(current_setting('o.b')::uuid, 1), 'CHF', 'the draft is in CHF now');
select is(pg_temp.code(pg_temp.confirm(current_setting('o.b')::uuid, 1, 3)), 'ok', 'the order is confirmed in CHF');
select is((select frozen #>> '{totals,currency}' from public.customer_order_revisions
            where order_id = current_setting('o.b')::uuid and revision = 1), 'CHF', 'its frozen totals are in CHF');
update public.workspaces set currency_code = 'EUR' where id = pg_temp.u(101);
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('o.b')))), 'ok', 'fixture: the order is amended');
select is(pg_temp.stored(current_setting('o.b')::uuid, 2), 'CHF', 'the amended draft keeps the currency');
select is(pg_temp.refusal(pg_temp.save(current_setting('o.b')::uuid, 1, '{"currency": "EUR"}')), 'DKQ03 currency',
  'the currency changed after the first confirmation, in the amended draft: refused, even to the business''s');
select is(pg_temp.code(pg_temp.save(current_setting('o.b')::uuid, 1, null)), 'ok',
  'a save sending no header keeps the order''s currency: accepted');
select is(pg_temp.code(pg_temp.save(current_setting('o.b')::uuid, 2, '{"currency": null}')), 'ok',
  'a currency sent as none falls back to the order''s: accepted');
select is(pg_temp.stored(current_setting('o.b')::uuid, 2), 'CHF', 'and the amended draft is still in CHF');
select is(pg_temp.refusal(pg_temp.confirm(current_setting('o.b')::uuid, 2, 3)), 'DKQ06 currency',
  'an amendment the issuer would price in another currency than the order''s is not confirmed');

select * from finish();
rollback;
