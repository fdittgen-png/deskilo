-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4573 (1053): the customer's age confirmed at the till is kept on the receipt line. A line of an item with a minimum
-- age is taken only with the age confirmed for at least that minimum, and its frozen line names the age and the member
-- who confirmed it; without the confirmation, or below the minimum, it is refused (DKL02 line_N_age) with nothing
-- written and no number drawn. An item without an age limit asks for none, and a sale from an app that sends no age
-- (v1.0.3) is refused only at its age-restricted line. The age in force is the item's own, else its sub-group's, else its
-- group's; the member named is the one who drafted the line, whoever finalizes it, and never a member the body names.
-- Rolled back.
begin;
select plan(14);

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
create or replace function pg_temp.draft(p_req int, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), null, null, p_body))
$f$;
create or replace function pg_temp.fin(p_req int, p_receipt uuid, p_rev int, p_tenders text, p_user int default 1) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;
-- a line of [item], with [age] confirmed when given
create or replace function pg_temp.line(p_item int, p_age int default null) returns text language sql as $f$
  select format('{"item_id": "%s", "quantity": "1", "supply": "general"%s}', pg_temp.u(p_item),
    case when p_age is null then '' else format(', "age_confirmed": %s', p_age) end)
$f$;
create or replace function pg_temp.rows() returns int language sql stable as $f$
  select count(*)::int from public.counter_receipts where workspace_id = pg_temp.u(101)
$f$;
create or replace function pg_temp.numbered() returns int language sql stable as $f$
  select count(*)::int from public.counter_receipts where workspace_id = pg_temp.u(101) and number is not null
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cage-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Counter ages', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, stockable, min_age) values
  (pg_temp.u(301), pg_temp.u(101), 'Cider', 450, true, false, 18),
  (pg_temp.u(302), pg_temp.u(101), 'Juice', 300, true, false, null);
-- an age set only on the group's parent: Drinks (18) > Ciders (none) > Perry (none)
insert into public.item_groups (id, workspace_id, parent_id, name, min_age) values
  (pg_temp.u(851), pg_temp.u(101), null, 'Drinks', 18),
  (pg_temp.u(852), pg_temp.u(101), pg_temp.u(851), 'Ciders', null);
insert into public.services (id, workspace_id, name, price_cents, active, stockable, group_id) values
  (pg_temp.u(303), pg_temp.u(101), 'Perry', 500, true, false, pg_temp.u(852));

-- ── refused: no age, or one below the item's ──
select is(pg_temp.draft(901, '{"lines": [' || pg_temp.line(301) || ']}'), 'ERR DKL02 line_1_age',
  'a line of an item with a minimum age and no age confirmed is refused, naming the line');
select is(pg_temp.draft(902, '{"lines": [' || pg_temp.line(302) || ', ' || pg_temp.line(301, 16) || ']}'), 'ERR DKL02 line_2_age',
  'an age confirmed below the item''s minimum is refused the same way, naming that line');
select is(pg_temp.draft(903, '{"lines": [{"item_id": "' || pg_temp.u(301) || '", "quantity": "1", "supply": "general", "age_confirmed": "eighteen"}]}'),
  'ERR DKL02 line_1_age', 'an age that is not a number is refused, never by a raw cast error');
select is(pg_temp.rows(), 0, 'a refused line leaves no receipt');

-- ── an app that sends no age (v1.0.3's shape): only the age-restricted line is refused, the rest of its sales go on ──
select is(pg_temp.draft(905, '{"lines": [' || pg_temp.line(302) || ', ' || pg_temp.line(301) || ']}'), 'ERR DKL02 line_2_age',
  'a sale from an app that sends no age is refused at its age-restricted line');
select is(pg_temp.f(pg_temp.draft(906, '{"lines": [' || pg_temp.line(302) || ']}'), 'state'), 'draft',
  'the same sale without that line goes through: an app that sends no age still sells everything else');

-- ── accepted: the age confirmed freezes with the line ──
select set_config('t.ok', pg_temp.draft(904, '{"lines": [' || pg_temp.line(301, 18) || ', ' || pg_temp.line(302) || ']}'), false);
select is(pg_temp.f(current_setting('t.ok'), 'state'), 'draft', 'the sale with its age confirmed is drafted, and the item without a limit asks for none');
select is(pg_temp.numbered(), 0, 'nothing is numbered before the finalize');
select set_config('t.fin', pg_temp.fin(910, pg_temp.f(current_setting('t.ok'), 'receipt_id')::uuid, 1, '[{"kind": "cash", "amount_minor": 750}]'), false);
select is((pg_temp.f(current_setting('t.fin'), 'number') is not null)::text, 'true', 'the sale is finalized for cash, numbered');
select is((select frozen -> 'age_confirmed' from public.counter_receipt_lines
            where receipt_id = pg_temp.f(current_setting('t.ok'), 'receipt_id')::uuid and line_no = 1),
  jsonb_build_object('min_age', 18, 'by', pg_temp.u(201)), 'the frozen line names the age checked and the member who checked it');
select is((select frozen ? 'age_confirmed' from public.counter_receipt_lines
            where receipt_id = pg_temp.f(current_setting('t.ok'), 'receipt_id')::uuid and line_no = 2),
  false, 'a line without an age limit freezes no age');


-- ── the age in force comes down from the groups; the member named is the one who drafted ──
select is(pg_temp.draft(911, '{"lines": [' || pg_temp.line(303) || ']}'), 'ERR DKL02 line_1_age',
  'an age set only on the item''s group''s parent is in force: the line without it is refused');
select set_config('t.perry', pg_temp.draft(912, format('{"lines": [{"item_id": "%s", "quantity": "1", "supply": "general", "age_confirmed": 18, "age_confirmed_by": "%s"}]}', pg_temp.u(303), pg_temp.u(202))), false);
select is((select frozen #>> '{input,age_confirmed_by}' from public.counter_receipt_lines where receipt_id = pg_temp.f(current_setting('t.perry'), 'receipt_id')::uuid),
  pg_temp.u(201)::text, 'the drafted line names its drafter, never the member the body names');
select set_config('t.perry_fin', pg_temp.fin(913, pg_temp.f(current_setting('t.perry'), 'receipt_id')::uuid, 1, '[{"kind": "cash", "amount_minor": 500}]', 2), false);
select is((select frozen -> 'age_confirmed' from public.counter_receipt_lines where receipt_id = pg_temp.f(current_setting('t.perry'), 'receipt_id')::uuid),
  jsonb_build_object('min_age', 18, 'by', pg_temp.u(201)), 'finalized by another member, the frozen line still names the one who confirmed the age');

select * from finish();
rollback;
