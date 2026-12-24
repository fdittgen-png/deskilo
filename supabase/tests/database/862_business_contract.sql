-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5203 PR 2 / 1215: a cost the business pays itself is a contract. A telephone contract of 35.00 a month from
-- 1 January 2026, saved by the owner with only purchases and scheduled expenses on (no lease, no rented room):
-- the sweep makes its occurrences, the supplier's bill is matched to January, a bill of 40.00 for February leaves
-- 5.00 accepted as a difference, confirm_expense_occurrence refuses the occurrence and no member is credited. The
-- commitments page reads the contract by its id. Refused, each followed by a readback: a member without
-- managePurchases (DKN01), purchases off and scheduled expenses off (0A000), and bad input (DKX13 with its field).
-- Expected values are written by hand.
begin;
select plan(25);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.as_json(p_user uuid, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(p_user);
  execute p_sql into v;
  reset role;
  return v;
exception when others then
  reset role;
  return jsonb_build_object('error', sqlerrm, 'state', sqlstate);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005203' || lpad(n::text, 4, '1'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.rq(n int) returns uuid language sql as $$
  select ('c0000000-0000-4000-8000-00005203' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the refusal of saving [p_contract] as [p_user]: its sqlstate and detail, or 'saved'
create function pg_temp.refusal(p_user uuid, p_contract jsonb, p_req int) returns text language plpgsql as $$
declare
  v_state text;
  v_detail text;
begin
  perform pg_temp.act_as(p_user);
  perform public.save_business_contract_v1(current_setting('t.a')::uuid, p_contract, pg_temp.rq(p_req));
  reset role;
  return 'saved';
exception when others then
  get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
  reset role;
  return v_state || coalesce(':' || nullif(v_detail, ''), '');
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.phone(p_overrides jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('supplier_id', '00000000-0000-4000-8000-0000520300a1', 'title', 'Telephone and internet',
    'amount_cents', 3500, 'unit', 'month', 'every', 1, 'starts_on', '2026-01-01') || p_overrides;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.bill(p_ref text, p_gross int, p_supplier uuid default '00000000-0000-4000-8000-0000520300a1') returns text
language plpgsql as $$
declare v_id text;
begin
  v_id := pg_temp.as_json(pg_temp.u(1), format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)',
    current_setting('t.a'), gen_random_uuid(), jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(current_setting('t.a')::uuid), 'supplier_id', p_supplier,
      'original_reference', p_ref, 'due_on', '2026-12-15', 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Telephone', 'gross_cents', p_gross,
        'net_cents', p_gross * 5 / 6, 'tax_cents', p_gross - p_gross * 5 / 6, 'tax_rate_percent', 20)))::text)) ->> 'purchase_id';
  perform pg_temp.as_json(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, 1, %L)', current_setting('t.a'), v_id, gen_random_uuid()));
  return v_id;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.occ(p_month int) returns uuid language sql as $$
  select o.id from public.expense_occurrences o
   where o.schedule_id = current_setting('t.c')::uuid and o.due_on = make_date(2026, p_month, 1);
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.match(p_purchase text, p_cents int, p_month int, p_req int) returns jsonb language plpgsql as $$
begin
  return pg_temp.as_json(pg_temp.u(1), format('select public.match_purchase_commitments_v1(%L, %L, 1, %L::jsonb, %L)',
    current_setting('t.a'), p_purchase, jsonb_build_array(jsonb_build_object('occurrence_id', pg_temp.occ(p_month),
      'line_no', 1, 'allocated_cents', p_cents))::text, pg_temp.rq(p_req)));
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.schedules() returns int language sql as $$
  select count(*)::int from public.expense_schedules where workspace_id = current_setting('t.a')::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@business-contract.test', '', now(), now(), now()
  from generate_series(1, 2) i;
-- 1 owner, 2 plain member
do $seed$
begin
  perform pg_temp.act_as(pg_temp.u(1));
  perform set_config('t.a', public.create_workspace('Contract A', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
  reset role;
end
$seed$;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"supplyExpenses": true, "scheduledExpenses": true,
       "purchases": true, "premisesLease": false, "externalRooms": false, "invoicing": true, "inputVat": true,
       "vatManagement": true}'
 where id = current_setting('t.a')::uuid;
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at) values
 (current_setting('t.a')::uuid, pg_temp.u(2), false, false, 'active', 100, '2026-01-01'::date);
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000520300a1', current_setting('t.a')::uuid, '1', 'Opale Telecom', 'active'),
 ('00000000-0000-4000-8000-0000520300a2', current_setting('t.a')::uuid, '2', 'Autre Fournisseur', 'active'),
 ('00000000-0000-4000-8000-0000520300a3', current_setting('t.a')::uuid, '3', 'Ancien Fournisseur', 'archived');
create temp table seed as select (select count(*) from public.ledger_entries) as ledger;
grant select on seed to authenticated;

-- ── the contract ────────────────────────────────────────────────────────
do $save$
begin
  perform set_config('t.save', pg_temp.as_json(pg_temp.u(1), format('select public.save_business_contract_v1(%L, %L::jsonb, %L)',
    current_setting('t.a'), pg_temp.phone()::text, pg_temp.rq(1)))::text, true);
  perform set_config('t.c', coalesce(current_setting('t.save')::jsonb ->> 'id', gen_random_uuid()::text), true);
end
$save$;
select is(current_setting('t.save')::jsonb ->> 'error', null, 'the owner saves a telephone contract of 35.00 a month');
select is((select origin || '/' || (contract_id = id)::text || '/' || status || '/' || amount_cents || '/' || supplier_id
             from public.expense_schedules where id = current_setting('t.c')::uuid),
  'workspace_contract/true/active/3500/00000000-0000-4000-8000-0000520300a1',
  'it is a contract of the space, its own contract, active, 35.00, paid to its supplier');
select is(pg_temp.as_json(pg_temp.u(1), format('select public.save_business_contract_v1(%L, %L::jsonb, %L)',
    current_setting('t.a'), pg_temp.phone()::text, pg_temp.rq(1))) ->> 'id', current_setting('t.c'),
  'the same request saves nothing twice: it answers the same contract');
select is(pg_temp.schedules(), 1, 'one schedule in the space');

do $sweep$
begin
  perform pg_temp.as_json(pg_temp.u(1), format('select public.sweep_expense_schedules(%L)', current_setting('t.a')));
end
$sweep$;
select is((select amount_cents from public.expense_occurrences where id = pg_temp.occ(1)), 3500,
  'the sweep makes January''s occurrence of 35.00');
select is((select amount_cents from public.expense_occurrences where id = pg_temp.occ(2)), 3500,
  'and February''s');

-- ── the bill is matched ─────────────────────────────────────────────────
do $bills$
begin
  perform set_config('t.jan', pg_temp.bill('TEL-JAN', 3500), true);
  perform set_config('t.feb', pg_temp.bill('TEL-FEB', 4000), true);
  perform set_config('t.other', pg_temp.bill('OTHER-JAN', 3500, '00000000-0000-4000-8000-0000520300a2'), true);
end
$bills$;
select ok(pg_temp.match(current_setting('t.jan'), 3500, 1, 10) ? 'match_ids',
  'with no lease and no rented room, the January bill is matched to January''s telephone');
select is((select coalesce(sum(allocated_cents), 0)::bigint from public.purchase_commitment_matches where occurrence_id = pg_temp.occ(1)),
  3500::bigint, 'January is matched in full: 35.00');
select ok(pg_temp.match(current_setting('t.other'), 3500, 2, 11) ? 'error',
  'a bill of another supplier is not matched to the contract');
select ok(pg_temp.match(current_setting('t.feb'), 3500, 2, 12) ? 'match_ids', 'February''s bill of 40.00 covers its 35.00');
select is(pg_temp.as_json(pg_temp.u(1), format('select public.accept_commitment_variance_v1(%L, %L, %L, 1, 500, %L, %L)',
    current_setting('t.a'), pg_temp.occ(2), current_setting('t.feb'), 'roaming abroad', pg_temp.rq(13))) ->> 'error', null,
  'the 5.00 above the contract is accepted with its reason');
select is((select e ->> 'matched_cents' from jsonb_array_elements(pg_temp.as_json(pg_temp.u(1),
    format('select public.purchase_commitment_page_v1(%L, %L, null, 100)', current_setting('t.a'), current_setting('t.c'))) -> 'occurrences') e
   where e ->> 'due_on' = '2026-01-01'), '3500', 'the commitments page reads the contract by its id: January matched');

-- ── never a member's outlay ─────────────────────────────────────────────
select ok(pg_temp.as_json(pg_temp.u(1), format('select public.confirm_expense_occurrence(%L, 3500)', pg_temp.occ(3)))
    ->> 'error' like 'a contract occurrence is matched%', 'confirm_expense_occurrence refuses the contract''s occurrence');
select is((select status from public.expense_occurrences where id = pg_temp.occ(3)), 'awaiting_member',
  'the occurrence stays an expected obligation');
select is((select count(*)::int from public.ledger_entries), (select ledger::int from seed),
  'no member account is credited');

-- ── refusals, each read back ────────────────────────────────────────────
select is(pg_temp.refusal(pg_temp.u(2), pg_temp.phone(), 20), 'DKN01', 'a member without managePurchases is refused');
update public.workspaces set feature_flags = feature_flags || '{"purchases": false}' where id = current_setting('t.a')::uuid;
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone(), 21), '0A000', 'refused while purchases are off');
update public.workspaces set feature_flags = feature_flags || '{"purchases": true, "scheduledExpenses": false}'
 where id = current_setting('t.a')::uuid;
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone(), 22), '0A000', 'refused while scheduled expenses are off');
update public.workspaces set feature_flags = feature_flags || '{"scheduledExpenses": true}' where id = current_setting('t.a')::uuid;
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone('{"supplier_id": null}'), 23), 'DKX13:supplier', 'a contract names its supplier');
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone('{"supplier_id": "00000000-0000-4000-8000-0000520300a3"}'), 24),
  'DKX13:supplier', 'an archived supplier is refused');
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone('{"amount_cents": 0}'), 25), 'DKX13:amount', 'an amount of zero is refused');
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone('{"title": "  "}'), 26), 'DKX13:title', 'a blank title is refused');
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone('{"every": 0}'), 27), 'DKX13:rhythm', 'an interval of 0 is refused');
select is(pg_temp.refusal(pg_temp.u(1), pg_temp.phone('{"ends_on": "2025-12-31"}'), 28), 'DKX13:dates',
  'an end before the start is refused');
select is(pg_temp.schedules(), 1, 'readback: no refused call saved a schedule');

select * from finish();
rollback;
