-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3855 / #4690 step 2 (1107): a supplier and a member of the same business are linked as one person by a command that
-- needs purchases and billing customers both; the same link again changes nothing, a link changed meanwhile is refused,
-- a merged person is followed, the column is never written by hand. A member who leaves keeps their roles' records:
-- the teacher's member link is cleared and those who manage members are told; the supplier link goes on erasure only.
-- The reader names a paused member and a billing customer too, both debtors of one person as two rows, and says nothing
-- of a customer to who may not read the customers. Linking and unlinking move no money: ledger, invoices, matches,
-- obligations and payments stay row for row, and what is owed in each direction is read apart. A billing grant and a
-- tax number make or end no link. Rolled back.
begin;
select plan(38);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00003855' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;
create function pg_temp.back() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'party3855-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 7) n;
-- 1 the owner, 2 an admin who manages purchases only, 3 and 5 members who also supply, 4 the owner of another business,
-- 6 a paused member who also supplies, 7 an account that reads a customer's invoices through a billing grant
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions) values
  (pg_temp.u(101), 'Party 3855', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"admin": ["managePurchases"], "member": []}'),
  (pg_temp.u(102), 'Other 3855', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{}');
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb)
  || '{"moneyTab": true, "invoicing": true, "billingCustomers": true}'::jsonb
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'paused', '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(301), pg_temp.u(101), '1', 'Mats by Tom'),
  (pg_temp.u(302), pg_temp.u(101), '2', 'Towels by Ana'),
  (pg_temp.u(303), pg_temp.u(101), '3', 'Nordlicht GmbH'),
  (pg_temp.u(304), pg_temp.u(101), '4', 'Chairs by Paul');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Tom', pg_temp.u(203));

select pg_temp.act_as(pg_temp.u(2));
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(301), pg_temp.u(203)),
  'DKN01', null, 'purchases alone do not link a supplier to a member');
select pg_temp.back();

select pg_temp.act_as(pg_temp.u(1));
select is((public.supplier_party_link_v1(pg_temp.u(301), pg_temp.u(203)) ->> 'changed')::boolean, true,
  'the owner links the supplier to the member');
select pg_temp.back();
select is((select person_id from public.suppliers where id = pg_temp.u(301)),
  (select person_id from public.members where id = pg_temp.u(203)), 'the supplier is the member''s person');
select pg_temp.act_as(pg_temp.u(2));
select is(public.supplier_party_members_v1(pg_temp.u(101)) -> 0 ->> 'member', pg_temp.u(203)::text,
  'a purchases manager reads which member the supplier is');
select pg_temp.back();
select pg_temp.act_as(pg_temp.u(4));
select throws_ok(format($$select public.supplier_party_members_v1(%L)$$, pg_temp.u(101)), 'DKN01', null,
  'another business does not read them');
select pg_temp.back();
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'supplier_party_link'),
  1, 'the link leaves one event');

select pg_temp.act_as(pg_temp.u(1));
select is((public.supplier_party_link_v1(pg_temp.u(301), pg_temp.u(203),
  (select person_id from public.suppliers where id = pg_temp.u(301))) ->> 'changed')::boolean, false,
  'the same link again changes nothing');
select throws_ok(format($$select public.supplier_party_unlink_v1(%L, %L)$$, pg_temp.u(301), pg_temp.u(999)),
  'DKU09', null, 'an unlink over a link that is not the one seen is refused');
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(301), pg_temp.u(204)),
  'DKU08', null, 'a member of another business is not a subject here');
select pg_temp.back();
select throws_ok(format($$update public.suppliers set person_id = null where id = %L$$, pg_temp.u(301)),
  'DKU09', null, 'the link is never written by hand, whoever writes');

-- a merge: the member's person is merged into another; the link follows it
insert into public.directory_people (id) values (pg_temp.u(501));
update public.directory_people set merged_into = pg_temp.u(501)
 where id = (select person_id from public.members where id = pg_temp.u(203));
select is(public.directory_person_canonical((select person_id from public.suppliers where id = pg_temp.u(301))),
  pg_temp.u(501), 'the link resolves through the merge');

select pg_temp.act_as(pg_temp.u(1));
select is((public.supplier_party_unlink_v1(pg_temp.u(301),
  (select person_id from public.suppliers where id = pg_temp.u(301))) ->> 'changed')::boolean, true,
  'the owner unlinks over the link seen');
select is((public.supplier_party_link_v1(pg_temp.u(301), pg_temp.u(203)) ->> 'person_id')::uuid, pg_temp.u(501),
  'a new link names the merged person');
select pg_temp.back();

-- leaving: the teacher and the supplier stay, the teacher's member link goes, the supplier link stays
update public.members set status = 'exited' where id = pg_temp.u(203);
select is((select member_id from public.session_practitioners where id = pg_temp.u(401)), null,
  'the teacher stays without the member who left');
select ok((select person_id from public.suppliers where id = pg_temp.u(301)) is not null,
  'leaving does not unlink the supplier');
select is((select jsonb_array_length(payload -> 'teachers') from public.events
            where workspace_id = pg_temp.u(101) and type = 'member_roles_left'), 1,
  'those who manage members are told which roles are left without their person');
select ok(not public.event_type_waits_for_decision('member_roles_left'), 'the notice waits for no decision');
select is((select (payload ->> 'suppliers')::int from public.events
            where workspace_id = pg_temp.u(101) and type = 'member_roles_left'), 1,
  'the notice counts the supplier records, it does not name them');
select ok(not (select public_consent from public.session_practitioners where id = pg_temp.u(401)),
  'the member''s consent to the public page goes with them');

-- erasure: the supplier link goes when no other subject of the business is that person
select pg_temp.act_as(pg_temp.u(1));
select public.supplier_party_link_v1(pg_temp.u(302), pg_temp.u(205));
select pg_temp.back();
select set_config('deskilo.member_erasure', 'on', true);
update public.members set status = 'exited' where id = pg_temp.u(205);
select set_config('deskilo.member_erasure', '', true);
select is((select person_id from public.suppliers where id = pg_temp.u(302)), null,
  'erasure unlinks the supplier, which stays');
select is((select count(*)::int from public.suppliers where id = pg_temp.u(302)), 1, 'the supplier record stays');

-- a supplier is linked only to a present member: who left, or was erased, is no subject any more
select pg_temp.act_as(pg_temp.u(1));
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(302), pg_temp.u(205)),
  'DKU08', null, 'an erased member is not linked again');
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(302), pg_temp.u(203)),
  'DKU08', null, 'nor is a member who left');
select pg_temp.back();

-- ── who the reader names: every subject the link accepts ───────────────
-- The members the reader answers for a supplier, in its order: 'none' for a link without one, 'no row' for no link.
create function pg_temp.members_of(p_supplier uuid) returns text language sql as $$
  select coalesce(string_agg(coalesce(x.r ->> 'member', 'none'), ',' order by x.n), 'no row')
    from jsonb_array_elements(public.supplier_party_members_v1(pg_temp.u(101))) with ordinality x(r, n)
   where x.r ->> 'supplier' = p_supplier::text;
$$;
grant execute on function pg_temp.members_of(uuid) to authenticated;

select pg_temp.act_as(pg_temp.u(1));
select set_config('t.company', public.billing_customer_create_v1(pg_temp.u(101),
  '{"company": "Nordlicht GmbH", "vat_id": "DE123456789"}'::jsonb)::text, true);
select set_config('t.shop', public.billing_customer_create_v1(pg_temp.u(101),
  '{"company": "Nordlicht Handel"}'::jsonb)::text, true);
select public.supplier_party_link_v1(pg_temp.u(303), current_setting('t.company')::uuid);
select public.supplier_party_link_v1(pg_temp.u(304), pg_temp.u(206));
select is(pg_temp.members_of(pg_temp.u(303)), current_setting('t.company'),
  'a supplier linked to a billing customer answers that customer');
select is(pg_temp.members_of(pg_temp.u(304)), pg_temp.u(206)::text,
  'a supplier linked to a paused member answers that member');
select is(pg_temp.members_of(pg_temp.u(301)), 'none', 'a person who left answers no member');
select pg_temp.back();
select pg_temp.act_as(pg_temp.u(2));
select is(pg_temp.members_of(pg_temp.u(303)), 'no row',
  'who may not read the billing customers is not told that the supplier is one');
select is(pg_temp.members_of(pg_temp.u(304)), pg_temp.u(206)::text, 'and still reads the member a supplier is');
select pg_temp.back();

-- the shop turns out to be the company's person: one person, two debtors
update public.directory_people set merged_into = (select person_id from public.members where id = current_setting('t.company')::uuid)
 where id = (select person_id from public.members where id = current_setting('t.shop')::uuid);
select pg_temp.act_as(pg_temp.u(1));
select is(pg_temp.members_of(pg_temp.u(303)),
  (select string_agg(c, ',' order by c) from unnest(array[current_setting('t.company'), current_setting('t.shop')]) c),
  'one person with two billing customers answers both, as two rows');
select pg_temp.back();

-- ── linking moves no money ──────────────────────────────────────────────
-- One person (the paused member) with a personal credit of 100.00, a company that owes 300.00 and has paid another
-- invoice of 50.00, a supplier bill of 200.00 of which 50.00 is paid, and an expense of 40.00 owed to the member.
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb)
  || '{"moneyTab": true, "purchases": true, "invoicing": true, "billingCustomers": true}'::jsonb
 where id = pg_temp.u(101);
update public.directory_people set merged_into = (select person_id from public.members where id = pg_temp.u(206))
 where id = (select person_id from public.members where id = current_setting('t.company')::uuid);
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(206), 'credit', 'payment', 10000, 'paid ahead', '2026-09'),
  (pg_temp.u(602), pg_temp.u(101), current_setting('t.company')::uuid, 'credit', 'payment', 5000, 'bank transfer', '2026-09');
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, period, issued_at, kind, source,
                             service_date, due_on)
select x.id, pg_temp.u(101), current_setting('t.company')::uuid, pg_temp.u(201), x.number, x.number, '[]'::jsonb, x.cents, 'EUR',
       'Nordlicht GmbH', 'Party 3855', 'Owner', 'sig', null, '2026-10-01', 'full', 'standalone', '2026-10-01', '2026-10-31'
  from (values (pg_temp.u(611), 'P-1', 30000), (pg_temp.u(612), 'P-2', 5000)) x(id, number, cents);
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, credit_ledger_id)
values (pg_temp.u(101), pg_temp.u(612), 5000, 'exact', pg_temp.u(602));
insert into public.purchase_documents (id, workspace_id, kind, state, currency, supplier_id, submitter_member_id,
                                       payer_kind, payer_member_id, decided_by_member_id) values
  (pg_temp.u(621), pg_temp.u(101), 'bill', 'approved', 'EUR', pg_temp.u(303), pg_temp.u(201), 'unpaid', null, pg_temp.u(201)),
  (pg_temp.u(622), pg_temp.u(101), 'member_receipt', 'approved', 'EUR', null, pg_temp.u(206), 'member', pg_temp.u(206), pg_temp.u(201));
insert into public.purchase_obligations (id, workspace_id, purchase_id, creditor_kind, creditor_supplier_id,
                                         creditor_member_id, amount_cents, currency, state) values
  (pg_temp.u(631), pg_temp.u(101), pg_temp.u(621), 'supplier', pg_temp.u(303), null, 20000, 'EUR', 'open'),
  (pg_temp.u(632), pg_temp.u(101), pg_temp.u(622), 'member', null, pg_temp.u(206), 4000, 'EUR', 'open');
insert into public.outgoing_payments (id, workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method,
                                      reported_paid_on, state, actor_member_id, request_id)
values (pg_temp.u(641), pg_temp.u(101), 'supplier', pg_temp.u(303), 'EUR', 5000, 'bank_transfer', '2026-10-05', 'reported',
        pg_temp.u(201), pg_temp.u(642));
insert into public.purchase_settlement_allocations (id, workspace_id, obligation_id, payment_id, kind, amount_cents,
                                                    request_id, actor_member_id)
values (pg_temp.u(651), pg_temp.u(101), pg_temp.u(631), pg_temp.u(641), 'payment', 5000, pg_temp.u(652), pg_temp.u(201));

-- Every money row of the business, as it is stored.
create function pg_temp.money_rows() returns text language plpgsql as $$
declare v text := ''; v_rows text; v_table text;
begin
  foreach v_table in array array['ledger_entries', 'invoices', 'invoice_matches', 'invoice_match_payments',
      'purchase_obligations', 'outgoing_payments', 'purchase_settlement_allocations', 'billing_parties'] loop
    execute format('select string_agg(to_jsonb(t)::text, chr(10) order by to_jsonb(t)::text) from public.%I t
                     where t.workspace_id = $1', v_table) into v_rows using pg_temp.u(101);
    v := v || v_table || ': ' || coalesce(v_rows, '') || chr(10);
  end loop;
  return v;
end;
$$;
-- What the owner reads of the party, one reader per direction; the day is far ahead, so every row counts.
create function pg_temp.money_reads() returns jsonb language sql as $$
  select jsonb_build_object(
    'company', public.customer_statement_v1(pg_temp.u(101), current_setting('t.company')::uuid, '2099-12-31'),
    'member', public.customer_statement_v1(pg_temp.u(101), pg_temp.u(206), '2099-12-31'),
    'supplier', public.supplier_balances_v1(pg_temp.u(101)),
    'expenses', public.member_reimbursements_summary_v1(pg_temp.u(101)));
$$;
grant execute on function pg_temp.money_reads() to authenticated;

select set_config('t.rows', pg_temp.money_rows(), true) is not null as rows_kept;
select pg_temp.act_as(pg_temp.u(1));
select set_config('t.reads', pg_temp.money_reads()::text, true) is not null as reads_kept;
select is(concat_ws('|', r #>> '{company,currencies,0,still_due_cents}', r #>> '{member,currencies,0,unapplied_cents}',
                    r #>> '{supplier,rows,0,remaining_cents}', r #>> '{expenses,rows,0,remaining_cents}'),
  '30000|10000|15000|4000', 'linked, the four amounts are read apart: no difference and no sum of the two directions')
  from (select current_setting('t.reads')::jsonb as r) x;
select public.supplier_party_unlink_v1(pg_temp.u(303), (select person_id from public.suppliers where id = pg_temp.u(303)));
select is(pg_temp.money_reads(), current_setting('t.reads')::jsonb, 'unlinked, every reader answers the same amounts');
select pg_temp.back();
select is(pg_temp.money_rows(), current_setting('t.rows'), 'unlinking leaves every money row as it was');
select pg_temp.act_as(pg_temp.u(1));
select public.supplier_party_link_v1(pg_temp.u(303), current_setting('t.company')::uuid);
select is(pg_temp.money_reads(), current_setting('t.reads')::jsonb, 'linked again, every reader answers the same amounts');
select pg_temp.back();
select is(pg_temp.money_rows(), current_setting('t.rows'), 'linking leaves every money row as it was');

-- ── a billing grant and a tax number are no link ────────────────────────
select set_config('t.person', (select person_id::text from public.suppliers where id = pg_temp.u(303)), true) is not null as person_kept;
select pg_temp.act_as(pg_temp.u(1));
select set_config('t.grant', public.billing_access_invite_v1(pg_temp.u(101), current_setting('t.company')::uuid,
  pg_temp.u(701))::text, true) is not null as invited;
select pg_temp.back();
select pg_temp.act_as(pg_temp.u(7));
select public.billing_access_accept_v1(current_setting('t.grant')::jsonb ->> 'code');
select pg_temp.back();
select pg_temp.act_as(pg_temp.u(1));
select public.billing_access_revoke_v1((current_setting('t.grant')::jsonb ->> 'grant_id')::uuid, 'ended');
select is((select person_id::text from public.suppliers where id = pg_temp.u(303)), current_setting('t.person'),
  'revoking a billing grant leaves the link');
select public.billing_access_invite_v1(pg_temp.u(101), current_setting('t.company')::uuid, pg_temp.u(702));
select is((select person_id::text from public.suppliers where id = pg_temp.u(303)), current_setting('t.person'),
  'and so does renewing it');
select pg_temp.back();

insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier)
values (pg_temp.u(305), pg_temp.u(102), '1', 'Nordlicht GmbH', 'DE123456789', 'DE123456789');
select pg_temp.act_as(pg_temp.u(4));
select is(public.supplier_party_members_v1(pg_temp.u(102)), '[]'::jsonb,
  'the same tax number in another business gives no link');
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(305), current_setting('t.company')),
  'DKU08', null, 'nor can it be linked to a customer of this one');
select pg_temp.back();

select * from finish();
rollback;
