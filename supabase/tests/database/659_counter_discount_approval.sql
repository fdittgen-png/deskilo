-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4575 (1055): a till line's discount above the business's limit is approved at the till. A cashier without the right
-- is refused; a supervisor who holds approveCounterDiscounts approves it with their PIN for this receipt at the revision
-- the till holds, this item and at most this percent, and the line keeps who approved it; a member without the right, a
-- wrong PIN, a sale that changed meanwhile, another item, a larger percent, more of the item or another sale are
-- refused; the wrong PINs
-- lock the supervisor's approvals; a cashier who holds the right needs no PIN; a body never says who approved. Rolled back.
begin;
select plan(20);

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
create or replace function pg_temp.draft(p_user int, p_req int, p_receipt uuid, p_rev int, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_draft_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev, p_body))
$f$;
create or replace function pg_temp.approve(p_user int, p_receipt uuid, p_rev int, p_item int, p_pct text, p_approver int, p_pin text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_discount_approve_v1(%L, %L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), p_receipt, p_rev, pg_temp.u(p_item), p_pct, pg_temp.u(p_approver), p_pin))
$f$;
create or replace function pg_temp.line(p_extra text default '', p_qty text default '1') returns text language sql as $f$
  select format('{"lines": [{"item_id": "%s", "quantity": "%s"%s}]}', pg_temp.u(301), p_qty, p_extra)
$f$;
create or replace function pg_temp.total(p text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> '{totals,gross_minor}' else p end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the owner (1), a cashier (2), a supervisor who is an admin (3) and a member who may sell but not approve (4)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tdisc-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Till discounts FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "adminInvoicing": true}',
   '{"member": ["issueInvoices"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active');
insert into public.account_badge_pins (user_id, pin_hash)
select pg_temp.u(n), extensions.crypt('482615', extensions.gen_salt('bf', 4)) from generate_series(3, 4) n;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb),
  ('workspace', pg_temp.u(101), 'counter.max_discount_percent', '10'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active) values
  (pg_temp.u(301), pg_temp.u(101), 'Croissant', 500, true),
  (pg_temp.u(302), pg_temp.u(101), 'Baguette', 120, true);

-- the cashier alone: beyond the limit the discount is refused
select is(pg_temp.draft(2, 901, null, null, pg_temp.line(', "discount_percent": "15"')), 'ERR DKN01 {"max": 10, "reason": "discount_limit"}',
          'a cashier alone gives no discount beyond the limit');
select set_config('t.d', pg_temp.draft(2, 902, null, null, pg_temp.line()), false);
select is(pg_temp.total(current_setting('t.d')), '500', 'the sale is drafted at the item''s price');
create or replace function pg_temp.rid() returns uuid language sql as $f$ select pg_temp.f(current_setting('t.d'), 'receipt_id')::uuid $f$;
create or replace function pg_temp.rev() returns int language sql as $f$ select (select revision from public.counter_receipts where id = pg_temp.rid()) $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- whom to ask: the members who hold the right
select is(pg_temp.run_as(pg_temp.u(2), format('select (select string_agg(x ->> ''member_id'', '','' order by x ->> ''member_id'') from jsonb_array_elements(public.counter_discount_approvers_v1(%L)) x)', pg_temp.u(101))),
          pg_temp.u(201) || ',' || pg_temp.u(203), 'the cashier is offered the owner and the admin, never a member without the right');

-- refusals, in words; the line keeps its price
select is(pg_temp.approve(2, pg_temp.rid(), pg_temp.rev(), 301, '15', 204, '482615'), '{"ok": false, "reason": "not_allowed"}', 'a member without the right approves nothing, PIN or not');
select is(pg_temp.approve(2, pg_temp.rid(), pg_temp.rev(), 301, '15', 203, '000000'), '{"ok": false, "reason": "wrong_pin"}', 'a wrong PIN approves nothing');
select is(left(pg_temp.approve(2, pg_temp.rid(), pg_temp.rev() + 1, 301, '15', 203, '482615'), 9), 'ERR DKL10', 'a sale that changed meanwhile is asked again');
select is(pg_temp.approve(2, pg_temp.rid(), pg_temp.rev(), 302, '15', 203, '482615'), 'ERR DKL02 {"reason": "discount"}', 'an item the sale does not hold is not approved');
select is((select count(*)::int from public.counter_discount_approvals where outcome = 'approved'), 0, 'and none of them left an approval');

-- the supervisor's PIN: this receipt, this item, at most this percent
select set_config('t.a', pg_temp.approve(2, pg_temp.rid(), pg_temp.rev(), 301, '15', 203, '482615'), false);
select is(pg_temp.f(current_setting('t.a'), 'ok'), 'true', 'the supervisor''s right PIN approves 15 % on the croissant');
select is(pg_temp.total(pg_temp.draft(2, 903, pg_temp.rid(), pg_temp.rev(), pg_temp.line(', "discount_percent": "15", "discount_approval_id": "' || pg_temp.f(current_setting('t.a'), 'approval_id') || '"'))),
          '425', 'with the approval the cashier sells it 15 % off');
select is((select (frozen #>> '{input,discount_approved_by}') || ' ' || ((frozen #>> '{input,discount_approved_at}') is not null)::text
             from public.counter_receipt_lines where receipt_id = pg_temp.rid()),
          pg_temp.u(203) || ' true', 'and the line keeps who approved it and when');
select is(pg_temp.draft(2, 904, pg_temp.rid(), pg_temp.rev(), pg_temp.line(', "discount_percent": "20", "discount_approval_id": "' || pg_temp.f(current_setting('t.a'), 'approval_id') || '"')),
          'ERR DKN01 {"max": 10, "reason": "discount_limit"}', 'it covers no larger discount');
select is(pg_temp.draft(2, 905, null, null, pg_temp.line(', "discount_percent": "15", "discount_approval_id": "' || pg_temp.f(current_setting('t.a'), 'approval_id') || '"')),
          'ERR DKN01 {"max": 10, "reason": "discount_limit"}', 'nor another sale');
select is(pg_temp.draft(2, 906, null, null, format('{"lines": [{"item_id": "%s", "quantity": "1", "discount_percent": "15", "discount_approval_id": "%s"}]}', pg_temp.u(302), pg_temp.f(current_setting('t.a'), 'approval_id'))),
          'ERR DKN01 {"max": 10, "reason": "discount_limit"}', 'nor another item');

select is(pg_temp.draft(2, 909, pg_temp.rid(), pg_temp.rev(), pg_temp.line(', "discount_percent": "15", "discount_approval_id": "' || pg_temp.f(current_setting('t.a'), 'approval_id') || '"', '2')),
          'ERR DKN01 {"max": 10, "reason": "discount_limit"}', 'nor more of the item than the sale held when it was approved');
select is(pg_temp.draft(2, 910, pg_temp.rid(), pg_temp.rev(), format('{"lines": [{"item_id": "%1$s", "quantity": "1", "discount_percent": "15", "discount_approval_id": "%2$s"}, {"item_id": "%1$s", "quantity": "1", "discount_percent": "15", "discount_approval_id": "%2$s"}]}', pg_temp.u(301), pg_temp.f(current_setting('t.a'), 'approval_id'))),
          'ERR DKN01 {"max": 10, "reason": "discount_limit"}', 'nor the same quantity again on a second line');

-- a body never says who approved
select set_config('t.b', pg_temp.draft(2, 907, null, null, pg_temp.line(', "discount_percent": "5", "discount_approved_by": "' || pg_temp.u(201) || '"')), false);
select is((select frozen #>> '{input,discount_approved_by}' from public.counter_receipt_lines where receipt_id = pg_temp.f(current_setting('t.b'), 'receipt_id')::uuid),
          null, 'a discount within the limit carries no approver, whatever the body says');

-- who holds the right needs no PIN
select set_config('t.o', pg_temp.draft(3, 908, null, null, pg_temp.line(', "discount_percent": "15"')), false);
select is((select pg_temp.total(current_setting('t.o')) || ' ' || (frozen #>> '{input,discount_approved_by}') from public.counter_receipt_lines
            where receipt_id = pg_temp.f(current_setting('t.o'), 'receipt_id')::uuid),
          '425 ' || pg_temp.u(203), 'the admin gives 15 % off themselves, and the line names them');

-- wrong PINs lock the supervisor's approvals, the right PIN included
select ok((select count(*) from generate_series(1, 40) g
            where pg_temp.approve(2, pg_temp.rid(), pg_temp.rev(), 301, '15', 203, '111111') = '{"ok": false, "reason": "locked"}') > 0,
          'enough wrong PINs lock the supervisor''s approvals');
select is(pg_temp.approve(2, pg_temp.rid(), pg_temp.rev(), 301, '15', 203, '482615'), '{"ok": false, "reason": "locked"}', 'and then the right PIN waits too');

select * from finish();
rollback;
