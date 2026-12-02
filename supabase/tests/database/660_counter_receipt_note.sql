-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4583 (1058): a counter sale carries the customer's note. The draft keeps it trimmed and answers it back, a draft
-- without one clears it, a note over 500 characters or with a control character is refused in words, and a finalized receipt keeps the note it was
-- sold with. Rolled back.
begin;
select plan(10);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.draft(p_req int, p_receipt uuid, p_rev int, p_note text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev,
    jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('description', 'Haircut', 'quantity', '1', 'unit_price', '12.00',
      'supply', 'general', 'unit', jsonb_build_object('code', 'unit', 'label', 'unit', 'un_ece_code', 'C62'))))
    || case when p_note is null then '{}'::jsonb else jsonb_build_object('note', p_note) end))
$f$;
create or replace function pg_temp.note() returns text language sql stable as $f$
  select coalesce((select note from public.counter_receipts where workspace_id = pg_temp.u(101)), 'null')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cnote-1@example.invalid', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Counter note', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);

select set_config('t.d1', pg_temp.draft(901, null, null, '  Gift wrap, please  '), false);
select is(pg_temp.f(current_setting('t.d1'), 'note'), 'Gift wrap, please', 'the draft answers the note back, trimmed');
select is(pg_temp.note(), 'Gift wrap, please', 'and keeps it on the receipt');
select set_config('t.r', pg_temp.f(current_setting('t.d1'), 'receipt_id'), false);

-- each draft in a statement of its own: the receipt is read after it, not in the snapshot it started from
select set_config('t.d2', pg_temp.f(pg_temp.draft(902, current_setting('t.r')::uuid, 1, null), 'note'), false);
select is(current_setting('t.d2') || ' ' || pg_temp.note(), ' null', 'a draft without a note clears it');
select set_config('t.d3', pg_temp.f(pg_temp.draft(903, current_setting('t.r')::uuid, 2, '   '), 'note'), false);
select is(current_setting('t.d3') || ' ' || pg_temp.note(), ' null', 'a note of blanks is none');
select is(pg_temp.draft(904, current_setting('t.r')::uuid, 3, repeat('x', 501)), 'ERR DKL02 note',
  'a note over 500 characters is refused in words');
select is(pg_temp.note(), 'null', 'and changes nothing');
select is(pg_temp.draft(907, current_setting('t.r')::uuid, 3, 'Gift' || chr(27) || 'p'), 'ERR DKL02 note',
  'a note with a control character is refused: the receipt prints plain text');
select is(char_length(pg_temp.f(pg_temp.draft(905, current_setting('t.r')::uuid, 3, repeat('x', 500)), 'note')), 500,
  'a note of 500 characters is kept');

select is(left(pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_finalize_v1(%L, %L, %L, 4, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(906), current_setting('t.r'), '[{"kind": "cash", "amount_minor": 1200}]')), 1), '{',
  'the sale is made');
select throws_ok(format('update public.counter_receipts set note = %L where id = %L', 'changed', current_setting('t.r')),
  'DKL03', null, 'a finalized receipt keeps the note it was sold with');

select * from finish();
rollback;
