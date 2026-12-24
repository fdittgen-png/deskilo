-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5203 PR 1 / 1227: an open debit reads the occurrences a contract of the business expects. The lessor SCI Les
-- Tilleuls (its IBAN on file) has a rent of 1,000.00 from January to March 2026 and an advance of 150.00 in January;
-- Opale Télécom (no IBAN) a telephone of 35.00 in January. Contracts saved by the owner with purchases and scheduled
-- expenses on, occurrences made by the sweep. A debit of 1,000.00 to the lessor's IBAN on 3 January proposes the rent
-- of January first, by IBAN, as the debit's amount; the advance comes last with 850.00 of difference. 1,150.00
-- proposes the rent and the advance summed. 1,050.00 proposes the rent with 50.00 of difference. 35.00 to
-- "OPALE TELECOM" proposes the telephone of Opale Télécom by its name, folded. Nothing for a debit outside the
-- matching window, for a counterparty no supplier is, for a person without managePurchases (who still reads the
-- line), with scheduled expenses off, or for a debit a bill was recorded from. Once one bill of 1,150.00 is matched
-- on its one line to the rent and the advance of January, neither is proposed again: an occurrence already matched
-- is not proposed.
-- Expected values are written by hand.
begin;
select plan(18);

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
  select ('00000000-0000-4000-8000-00008660' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.rq(n int) returns uuid language sql as $$
  select ('c0000000-0000-4000-8000-00008660' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the line at [p_pos] as [p_user] reads it
create function pg_temp.line(p_user uuid, p_pos int) returns jsonb language plpgsql as $$
begin
  return (select e from jsonb_array_elements(pg_temp.as_json(p_user,
      format('select public.bank_statement_lines_v1(%L)', current_setting('t.st')))) e
   where (e ->> 'position')::int = p_pos);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- what the owner is proposed for the line at [p_pos]
create function pg_temp.exp(p_pos int) returns jsonb language sql as $$
  select coalesce(pg_temp.line(pg_temp.u(1), p_pos) -> 'expected_candidates', '"unread"'::jsonb);
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- one candidate as `<which>/<fit>/<named_by>/<difference>`, the occurrence named by its contract and month
create function pg_temp.say(p_c jsonb) returns text language sql as $$
  select case p_c ->> 'occurrence_id'
           when current_setting('t.rent1') then 'rent1' when current_setting('t.rent2') then 'rent2'
           when current_setting('t.rent3') then 'rent3' when current_setting('t.adv1') then 'adv1'
           when current_setting('t.tel1') then 'tel1' else coalesce(p_c ->> 'occurrence_id', 'none') end
         || '/' || coalesce(p_c ->> 'fit', '') || '/' || coalesce(p_c ->> 'named_by', '')
         || '/' || coalesce(p_c ->> 'difference_cents', '');
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.contract(p_supplier uuid, p_title text, p_cents int, p_ends text, p_req int) returns uuid
language plpgsql as $$
begin
  return (pg_temp.as_json(pg_temp.u(1), format('select public.save_business_contract_v1(%L, %L::jsonb, %L)',
    current_setting('t.a'), jsonb_build_object('supplier_id', p_supplier, 'title', p_title, 'amount_cents', p_cents,
      'unit', 'month', 'every', 1, 'starts_on', '2026-01-01', 'ends_on', p_ends)::text, pg_temp.rq(p_req))) ->> 'id')::uuid;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.occ(p_schedule uuid, p_month int) returns text language sql as $$
  select o.id::text from public.expense_occurrences o
   where o.schedule_id = p_schedule and o.due_on = make_date(2026, p_month, 1);
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@bank-expected.test', '', now(), now(), now()
  from generate_series(1, 2) i;
-- 1 owner, 2 a biller: reads the bank statements, does not manage purchases
do $seed$
declare
  r uuid;
begin
  perform pg_temp.act_as(pg_temp.u(1));
  perform set_config('t.a', public.create_workspace('Expected A', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
  reset role;
  update public.workspaces
     set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"supplyExpenses": true, "scheduledExpenses": true,
         "purchases": true, "premisesLease": false, "externalRooms": false, "invoicing": true, "inputVat": true,
         "vatManagement": true, "moneyTab": true, "bankImport": true, "customRoles": true}'
   where id = current_setting('t.a')::uuid;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at) values
   (current_setting('t.a')::uuid, pg_temp.u(2), false, false, 'active', 100, '2026-01-01'::date);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (current_setting('t.a')::uuid, 'biller', array['issueInvoices']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  values (current_setting('t.a')::uuid, r,
          (select id from public.members where workspace_id = current_setting('t.a')::uuid and user_id = pg_temp.u(2)));
  insert into public.suppliers (id, workspace_id, supplier_number, name, status, bank_revision) values
   ('00000000-0000-4000-8000-0000866000a1', current_setting('t.a')::uuid, '1', 'SCI Les Tilleuls', 'active', 1),
   ('00000000-0000-4000-8000-0000866000a2', current_setting('t.a')::uuid, '2', 'Opale Télécom', 'active', 0);
  insert into public.supplier_bank_revisions (workspace_id, supplier_id, revision, iban, validation)
  values (current_setting('t.a')::uuid, '00000000-0000-4000-8000-0000866000a1', 1, 'FR1420041010050500013M02606', 'valid');
end
$seed$;

do $contracts$
declare
  v_rent uuid := pg_temp.contract('00000000-0000-4000-8000-0000866000a1', 'Rent', 100000, '2026-03-31', 1);
  v_adv uuid := pg_temp.contract('00000000-0000-4000-8000-0000866000a1', 'Service charge advance', 15000, '2026-01-31', 2);
  v_tel uuid := pg_temp.contract('00000000-0000-4000-8000-0000866000a2', 'Telephone', 3500, '2026-01-31', 3);
  v_st uuid;
begin
  perform pg_temp.as_json(pg_temp.u(1), format('select public.sweep_expense_schedules(%L)', current_setting('t.a')));
  perform set_config('t.rent1', coalesce(pg_temp.occ(v_rent, 1), 'missing'), true);
  perform set_config('t.rent2', coalesce(pg_temp.occ(v_rent, 2), 'missing'), true);
  perform set_config('t.rent3', coalesce(pg_temp.occ(v_rent, 3), 'missing'), true);
  perform set_config('t.adv1', coalesce(pg_temp.occ(v_adv, 1), 'missing'), true);
  perform set_config('t.tel1', coalesce(pg_temp.occ(v_tel, 1), 'missing'), true);
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (current_setting('t.a')::uuid, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('e', 64),
          '2026-01-01', '2026-06-30')
  returning id into v_st;
  perform set_config('t.st', v_st::text, true);
  -- L1 -1,000.00 to the lessor's IBAN; L2 -1,150.00 and L4 -1,050.00 the same; L3 -35.00 to Opale by its name;
  -- L5 -1,000.00 to the lessor's IBAN in June; L6 -1,000.00 to nobody known; L7 -35.00 to Opale, a bill recorded from it.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash,
                                           counterparty_name, counterparty_iban)
  select v_st, current_setting('t.a')::uuid, 'FR7630006000011234567890189', x.n, x.d, x.d, x.cents, 'EUR',
         'TX' || x.n, '', lpad(x.n::text, 64, '6'), x.name, x.iban
    from (values (1, -100000, date '2026-01-03', 'LES TILLEULS GESTION', 'FR1420041010050500013M02606'),
                 (2, -115000, date '2026-01-05', 'LES TILLEULS GESTION', 'FR1420041010050500013M02606'),
                 (3, -3500, date '2026-01-02', 'OPALE TELECOM', ''),
                 (4, -105000, date '2026-01-03', 'LES TILLEULS GESTION', 'FR1420041010050500013M02606'),
                 (5, -100000, date '2026-06-30', 'LES TILLEULS GESTION', 'FR1420041010050500013M02606'),
                 (6, -100000, date '2026-01-03', 'Someone Else', 'DE89370400440532013000'),
                 (7, -3500, date '2026-01-02', 'Opale Telecom', '')) x(n, cents, d, name, iban);
end
$contracts$;

select isnt(current_setting('t.adv1'), 'missing', 'the sweep makes the occurrences of the three contracts');

-- ── what each debit is proposed ─────────────────────────────────────────
select is(pg_temp.say(pg_temp.exp(1) -> 0), 'rent1/exact/iban/0',
  'a debit of 1,000.00 to the lessor''s IBAN proposes the rent of January first, by IBAN, as the debit''s amount');
select is((select array_agg(pg_temp.say(e)) from jsonb_array_elements(pg_temp.exp(1)) e),
  array['rent1/exact/iban/0', 'rent2/exact/iban/0', 'rent3/exact/iban/0', 'adv1/differs/iban/85000'],
  'then the rents of February and March within the window, the advance last with its difference');
select is(pg_temp.say(pg_temp.exp(2) -> 0) || ' + ' || coalesce(pg_temp.exp(2) -> 0 -> 'partner' ->> 'occurrence_id', ''),
  'rent1/sum/iban/15000 + ' || current_setting('t.adv1'),
  '1,150.00 proposes the rent of January summed with the advance of January');
select is((select e -> 'partner' ->> 'occurrence_id' from jsonb_array_elements(pg_temp.exp(2)) e
            where e ->> 'occurrence_id' = current_setting('t.adv1')), current_setting('t.rent1'),
  'and the advance summed with the nearest rent');
select is(pg_temp.say(pg_temp.exp(4) -> 0), 'rent1/differs/iban/5000',
  '1,050.00 proposes the rent of January with 50.00 of difference');
select is((select array_agg(pg_temp.say(e)) from jsonb_array_elements(pg_temp.exp(3)) e),
  array['tel1/exact/name/0'], '35.00 to OPALE TELECOM proposes Opale Télécom''s telephone by its name, folded');
select is(pg_temp.exp(5), '[]'::jsonb, 'nothing is due within the window of a debit in June');
select is(pg_temp.exp(6), '[]'::jsonb, 'nothing for a counterparty no supplier is');

-- ── who reads it ────────────────────────────────────────────────────────
select is(pg_temp.line(pg_temp.u(2), 1) ->> 'amount_cents', '-100000', 'the biller reads the debit');
select is(pg_temp.line(pg_temp.u(2), 1) -> 'expected_candidates', '[]'::jsonb,
  'and is proposed nothing: the occurrences are for who manages purchases');
update public.workspaces set feature_flags = feature_flags || '{"scheduledExpenses": false}'
 where id = current_setting('t.a')::uuid;
select is(pg_temp.exp(1), '[]'::jsonb, 'nothing under the gate of the match: scheduled expenses off, no lease, no room');
update public.workspaces set feature_flags = feature_flags || '{"scheduledExpenses": true}'
 where id = current_setting('t.a')::uuid;

-- ── a debit a bill was recorded from ────────────────────────────────────
select ok(pg_temp.as_json(pg_temp.u(1), format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)',
    current_setting('t.a'), pg_temp.rq(10), jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(current_setting('t.a')::uuid),
      'supplier_id', '00000000-0000-4000-8000-0000866000a2', 'original_reference', 'TEL-JAN', 'payer_kind', 'unpaid',
      'source_bank_line_id', (pg_temp.line(pg_temp.u(1), 7) ->> 'id'),
      'lines', jsonb_build_array(jsonb_build_object('description', 'Telephone of January', 'gross_cents', 3500,
        'net_cents', 2917, 'tax_cents', 583, 'tax_rate_percent', 20)))::text)) ? 'purchase_id',
  'the telephone''s bill is recorded from the debit of 35.00');
select is(pg_temp.exp(7), '[]'::jsonb, 'a debit a bill was recorded from is proposed nothing more');

-- ── an occurrence already matched is not proposed ───────────────────────
do $bill$
declare
  v_id text;
begin
  v_id := pg_temp.as_json(pg_temp.u(1), format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)',
    current_setting('t.a'), pg_temp.rq(11), jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(current_setting('t.a')::uuid),
      'supplier_id', '00000000-0000-4000-8000-0000866000a1', 'original_reference', 'LOY-2026-01', 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Rent of January', 'gross_cents', 115000,
        'net_cents', 95833, 'tax_cents', 19167, 'tax_rate_percent', 20)))::text)) ->> 'purchase_id';
  perform pg_temp.as_json(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, 1, %L)',
    current_setting('t.a'), v_id, pg_temp.rq(12)));
  perform set_config('t.match', pg_temp.as_json(pg_temp.u(1),
    format('select public.match_purchase_commitments_v1(%L, %L, 1, %L::jsonb, %L)', current_setting('t.a'), v_id,
      jsonb_build_array(
        jsonb_build_object('occurrence_id', current_setting('t.rent1'), 'line_no', 1, 'allocated_cents', 100000),
        jsonb_build_object('occurrence_id', current_setting('t.adv1'), 'line_no', 1, 'allocated_cents', 15000))::text,
      pg_temp.rq(13)))::text, true);
end
$bill$;
select is(jsonb_array_length(current_setting('t.match')::jsonb -> 'match_ids'), 2,
  'one bill of 1,150.00: the rent and the advance of January are matched to its one line');
select is((select array_agg(pg_temp.say(e)) from jsonb_array_elements(pg_temp.exp(1)) e),
  array['rent2/exact/iban/0', 'rent3/exact/iban/0'],
  'the debit of 1,000.00 is no longer proposed the rent nor the advance of January, both matched');
select is((select count(*)::int from jsonb_array_elements(pg_temp.exp(2)) e
            where e ->> 'occurrence_id' in (current_setting('t.rent1'), current_setting('t.adv1'))
               or e -> 'partner' ->> 'occurrence_id' in (current_setting('t.rent1'), current_setting('t.adv1'))), 0,
  'nor is the debit of 1,150.00, alone or as a partner');
select is(pg_temp.say(pg_temp.exp(2) -> 0), 'rent2/differs/iban/15000',
  'what is left for it is the rent of February, 150.00 apart');

select * from finish();
rollback;
