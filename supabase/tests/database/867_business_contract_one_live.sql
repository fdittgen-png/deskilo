-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1231: a supplier has one live contract of the business per amount and rhythm. The owner saves a telephone
-- contract of 35.00 a month. A buyer who holds managePurchases but neither viewFinances nor approveExpenses reads no
-- schedule of the owner's, so the offer "this comes back every month" stays open for them: saving the same supplier,
-- amount and rhythm is refused (DKX14) and the readback finds one contract. The owner's request id still replays its
-- contract. Saved: the same supplier at another amount, at another rhythm, and the same contract once the first has
-- ended. Expected values are written by hand.
begin;
select plan(12);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005316' || lpad(n::text, 4, '1'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.rq(n int) returns uuid language sql as $$
  select ('c0000000-0000-4000-8000-00005316' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- saving [p_contract] as [p_user] with request [p_req]: the id it answers, or its sqlstate and detail
create function pg_temp.save(p_user uuid, p_contract jsonb, p_req int) returns text language plpgsql as $$
declare
  v jsonb;
  v_state text;
  v_detail text;
begin
  perform pg_temp.act_as(p_user);
  v := public.save_business_contract_v1(current_setting('t.a')::uuid, p_contract, pg_temp.rq(p_req));
  reset role;
  return v ->> 'id';
exception when others then
  get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
  reset role;
  return v_state || coalesce(':' || nullif(v_detail, ''), '');
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.phone(p_overrides jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('supplier_id', '00000000-0000-4000-8000-0000531600a1', 'title', 'Telephone and internet',
    'amount_cents', 3500, 'unit', 'month', 'every', 1, 'starts_on', '2026-01-01') || p_overrides;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the contracts of the space, read as the database holds them (no row security)
create function pg_temp.contracts() returns int language sql as $$
  select count(*)::int from public.expense_schedules
   where workspace_id = current_setting('t.a')::uuid and origin = 'workspace_contract';
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the schedules [p_user] reads under row security
create function pg_temp.visible(p_user uuid) returns int language plpgsql as $$
declare v int;
begin
  perform pg_temp.act_as(p_user);
  select count(*)::int into v from public.expense_schedules where workspace_id = current_setting('t.a')::uuid;
  reset role;
  return v;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@one-live-contract.test', '', now(), now(), now()
  from generate_series(1, 2) i;
-- 1 owner, 2 a buyer: manages the purchases, neither views the finances nor approves expenses
do $seed$
declare
  r uuid;
begin
  perform pg_temp.act_as(pg_temp.u(1));
  perform set_config('t.a', public.create_workspace('One contract A', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
  reset role;
  update public.workspaces
     set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"supplyExpenses": true, "scheduledExpenses": true,
         "purchases": true, "premisesLease": false, "externalRooms": false, "invoicing": true, "inputVat": true,
         "vatManagement": true, "customRoles": true}'
   where id = current_setting('t.a')::uuid;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at) values
   (current_setting('t.a')::uuid, pg_temp.u(2), false, false, 'active', 100, '2026-01-01'::date);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (current_setting('t.a')::uuid, 'buyer', array['managePurchases']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  values (current_setting('t.a')::uuid, r,
          (select id from public.members where workspace_id = current_setting('t.a')::uuid and user_id = pg_temp.u(2)));
  insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
   ('00000000-0000-4000-8000-0000531600a1', current_setting('t.a')::uuid, '1', 'Opale Telecom', 'active');
  perform set_config('t.c', coalesce(pg_temp.save(pg_temp.u(1), pg_temp.phone(), 1), ''), true);
end;
$seed$;

select ok(current_setting('t.c') ~ '^[0-9a-f-]{36}$', 'the owner saves a telephone contract of 35.00 a month');
-- the premise: without viewFinances or approveExpenses, row security shows a buyer only the schedules they made
select is(pg_temp.visible(pg_temp.u(2)), 0, 'the buyer reads no schedule of the owner''s, so the offer stays open');

-- ── the second live contract is refused ─────────────────────────────────
select is(pg_temp.save(pg_temp.u(2), pg_temp.phone(), 2), 'DKX14',
  'the buyer''s contract of the same supplier, amount and rhythm is refused');
select is(pg_temp.contracts(), 1, 'readback: one contract exists');
select is(pg_temp.save(pg_temp.u(2), pg_temp.phone('{"title": "Phone", "starts_on": "2026-03-01"}'), 3), 'DKX14',
  'another title and start do not make it another contract');
select is(pg_temp.contracts(), 1, 'readback: still one contract');
select is(pg_temp.save(pg_temp.u(1), pg_temp.phone(), 1), current_setting('t.c'),
  'the owner''s request id still replays its contract');
select is(pg_temp.contracts(), 1, 'readback: the replay saved nothing');

-- ── what is another contract ────────────────────────────────────────────
select ok(pg_temp.save(pg_temp.u(2), pg_temp.phone('{"amount_cents": 4500}'), 4) ~ '^[0-9a-f-]{36}$',
  'the same supplier at another amount is another contract');
select ok(pg_temp.save(pg_temp.u(2), pg_temp.phone('{"every": 3}'), 5) ~ '^[0-9a-f-]{36}$',
  'the same supplier and amount every three months is another contract');
-- ended directly: how a contract ends does not matter here, only that an ended one is no longer live
update public.expense_schedules set status = 'ended' where id = current_setting('t.c')::uuid;
select ok(pg_temp.save(pg_temp.u(2), pg_temp.phone(), 6) ~ '^[0-9a-f-]{36}$',
  'once the first contract has ended, the same contract is saved again');
select is(pg_temp.contracts(), 4, 'readback: the first, the two others and the new one');

select * from finish();
rollback;
