-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who recorded the payment of a bank movement: the person of the business who did, nobody for a payment the customer
-- declared, nobody once the profile of that person is closed. Rolled back.
begin;
select plan(7);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as
  $$ select ('00000000-0000-4000-8000-000016931' || lpad(n::text, 3, '0'))::uuid $$;
-- What [p_user] reads of the movements: each position with the name beside it, in order, or the refusal.
create or replace function pg_temp.names(p_user int) returns text language plpgsql as $f$
declare
  v text;
  -- made here: the person whose claims are set may not call the helper
  v_statement uuid := pg_temp.u(601);
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    select string_agg((r ->> 'position') || ' ' || coalesce(nullif(r ->> 'recorded_by_name', ''), '-'), ', ' order by (r ->> 'position')::int) into v
      from jsonb_array_elements(public.bank_statement_lines_v1(v_statement)) r;
  exception when others then
    v := 'refused: ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'recorded-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.profiles (id, display_name) select pg_temp.u(n), 'x' from generate_series(1, 4) n on conflict (id) do nothing;
update public.profiles p set display_name = v.name, first_name = v.name, last_name = 'Morel'
  from (values (1, 'Olga'), (2, 'Bruno'), (3, 'Clara'), (4, 'Remi')) v(n, name) where p.id = pg_temp.u(v.n);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Recorded', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"moneyTab": true, "invoicing": true, "bankImport": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
-- 1 recorded by the business, 2 declared by the customer, 3 taken from the movement itself, 4 with no payment
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, status, payload)
values (pg_temp.u(501), pg_temp.u(101), 'payment', 'submitted', pg_temp.u(202), pg_temp.u(203), 'confirmed', '{"amount_cents": 1000}'),
       (pg_temp.u(502), pg_temp.u(101), 'payment', 'submitted', pg_temp.u(203), pg_temp.u(203), 'confirmed', '{"amount_cents": 1000}');
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, event_id)
select pg_temp.u(400 + n), pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', 1000, 'Payment ' || n, '2026-10', case when n < 3 then pg_temp.u(500 + n) end
  from generate_series(1, 3) n;
insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(601), pg_temp.u(101), 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('d', 64), '2026-10-01', '2026-10-31');
insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                         transaction_id, reference, line_hash, payment_ledger_id)
select pg_temp.u(700 + n), pg_temp.u(601), pg_temp.u(101), 'FR7630006000011234567890189', n, '2026-10-21', '2026-10-21', 1000, 'EUR',
       'RB' || n, 'R' || n, lpad(n::text, 64, '9'), case when n < 4 then pg_temp.u(400 + n) end
  from generate_series(1, 4) n;
insert into public.bank_line_customer_payments (workspace_id, line_id, payment_ledger_id, member_id, amount_cents, request_id, actor_member_id)
values (pg_temp.u(101), pg_temp.u(703), pg_temp.u(403), pg_temp.u(203), 1000, pg_temp.u(903), pg_temp.u(201));

select is(pg_temp.names(1), '1 Bruno MOREL, 2 -, 3 Olga MOREL, 4 -', 'the business''s own are named, the customer''s declaration and a movement without a payment are not');
select is(pg_temp.names(3), 'refused: you may not read the bank statements', 'who may not read the bank reads no name either');
select is(pg_temp.names(4), 'refused: you may not do this for the bank statements', 'nor does somebody outside the business');
select ok(not has_function_privilege('authenticated', 'public.bank_line_recorded_by_name(public.bank_statement_lines)', 'execute'), 'nobody asks for the name alone');
select ok(not has_function_privilege('anon', 'public.bank_line_recorded_by_name(public.bank_statement_lines)', 'execute'), 'neither signed in nor not');
update public.members set status = 'exited' where id = pg_temp.u(202);
select is(pg_temp.names(1), '1 Bruno MOREL, 2 -, 3 Olga MOREL, 4 -', 'who left and keeps the profile open is still named');
insert into public.client_record_disposals (workspace_id, member_id, action, cause, request_id, disposed_by_member_id)
values (pg_temp.u(101), pg_temp.u(202), 'erase', 'membership_erasure', pg_temp.u(990), pg_temp.u(201));
select is(pg_temp.names(1), '1 -, 2 -, 3 Olga MOREL, 4 -', 'somebody whose profile is closed is not');

select * from finish();
rollback;
