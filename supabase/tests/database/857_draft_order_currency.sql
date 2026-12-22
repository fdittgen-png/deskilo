-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A draft order follows the business's currency until its first confirmation (1261). The owner changes the business's
-- currency as the app does, by writing the workspace's row, while the business has issued nothing. The next save of a
-- draft never confirmed, sending back the old currency as the editor does, is kept and stores the new currency, and its
-- answer says it; a new order sending another currency is in the business's too. An order confirmed once keeps the
-- currency it was confirmed in, and another one is still refused. Rolled back.
begin;
select plan(16);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00053560' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of [p_sql] as user n, or `ERR <code> <detail>`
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
       'draftcurrency' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
-- 1 owner and issuer of the business; 3 its customer. The business has issued nothing, so its currency may still change.
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Draft currency 5356', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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

-- one line of aprons
create function pg_temp.lines() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '20',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
-- saves the draft of order p_o (null: a new order) at version p_v with header p_h, as the issuer; the answer as text
create function pg_temp.save(p_o uuid, p_v int, p_h jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', 'Aprons', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_o, p_v, pg_temp.u(203), pg_temp.lines(), p_h))
$$;
-- the key [p_key] of a save's answer, null for a refusal
create function pg_temp.said(p_answer text, p_key text) returns text language sql immutable as $$
  select case when p_answer like '{%' then p_answer::jsonb ->> p_key end
$$;
-- the business's currency changed by its owner as the app changes it: a write of the workspace's row
create function pg_temp.business_currency(p_code text) returns text language sql as $$
  select pg_temp.run_as(1, format('update public.workspaces set currency_code = %L where id = %L returning currency_code',
    p_code, pg_temp.u(101)))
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

-- ── a draft saved in euros ──
select set_config('t.first', pg_temp.save(null, null, null), false);
select set_config('o.a', pg_temp.said(current_setting('t.first'), 'order_id'), false);
select is(pg_temp.said(current_setting('t.first'), 'currency'), 'EUR', 'the first save answers the business''s currency');
select is(pg_temp.stored(current_setting('o.a')::uuid, 1), 'EUR', 'and the draft stores it');

-- ── the business changes its currency; the draft never confirmed follows it ──
select is(pg_temp.business_currency('CHF'), 'CHF', 'fixture: the owner changes the business''s currency to CHF');
-- the editor sends the header back whole, with the currency it read
select set_config('t.again', pg_temp.save(current_setting('o.a')::uuid, 1, '{"currency": "EUR"}'), false);
select is(pg_temp.code(current_setting('t.again')), 'ok',
  'a draft never confirmed sending the old currency is saved, not refused');
select is(pg_temp.said(current_setting('t.again'), 'currency'), 'CHF', 'the save answers the business''s new currency');
select is(pg_temp.stored(current_setting('o.a')::uuid, 1), 'CHF', 'the draft stores the new currency');
select is(pg_temp.read(current_setting('o.a')::uuid) #>> '{revisions,0,currency}', 'CHF', 'and its JSON says it');
select is(pg_temp.said(pg_temp.save(current_setting('o.a')::uuid, 2, null), 'currency'), 'CHF',
  'a save sending no header keeps the new currency');
select is(pg_temp.said(pg_temp.save(null, null, '{"currency": "USD"}'), 'currency'), 'CHF',
  'a new order sending another currency is in the business''s');

-- ── confirmed once, the order keeps its currency ──
select is(pg_temp.code(pg_temp.confirm(current_setting('o.a')::uuid, 1, 3)), 'ok', 'fixture: the order is confirmed in CHF');
select is(pg_temp.business_currency('EUR'), 'EUR', 'fixture: the owner changes the business''s currency back to EUR');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('o.a')))), 'ok', 'fixture: the order is amended');
select is(pg_temp.stored(current_setting('o.a')::uuid, 2), 'CHF', 'the amended draft keeps the currency it was confirmed in');
select is(pg_temp.refusal(pg_temp.save(current_setting('o.a')::uuid, 1, '{"currency": "EUR"}')), 'DKQ03 currency',
  'an order confirmed once refuses another currency, even the business''s');
select is(pg_temp.said(pg_temp.save(current_setting('o.a')::uuid, 1, null), 'currency'), 'CHF',
  'its save answers the currency it was confirmed in');
select is(pg_temp.stored(current_setting('o.a')::uuid, 2), 'CHF', 'and the amended draft is still in CHF');

select * from finish();
rollback;
