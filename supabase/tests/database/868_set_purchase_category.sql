-- SPDX-License-Identifier: AGPL-3.0-or-later
-- set_purchase_category_v1 files a draft supplier bill under another expense category and changes nothing else: the
-- service dates, the payer, the lines and every other field stay as saved, whichever door saved them. It asks what the
-- draft save asks (an active member with managePurchases, purchases on, the revision read), resolves the category as
-- every door does (one of the business's own, active, or the retired one the draft already holds; none clears it) and
-- answers the new revision and category. A bill that is no longer a draft is DKD01, a stale revision DK409, a category
-- that is not the business's DKX01, no right or a document that is not a bill DKN01; each refusal is followed by a
-- readback that nothing moved. The request id replays the answer, and the same id with other arguments is DKG30. The
-- purchase detail names the category id. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005325' || lpad(n::text, 4, '0'))::uuid;
$$;
-- 'ERR <sqlstate> <detail>' for a refusal: the code is what the app reads, so the assertions compare it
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
create function pg_temp.cat(p_ws int, p_code text) returns uuid language sql stable as $f$
  select id from public.expense_categories where workspace_id = pg_temp.u(p_ws) and code = p_code
$f$;
create function pg_temp.draft(p_user int, p_payload jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.save_purchase_draft_v1(%L, gen_random_uuid(), 0, %L::jsonb)::text', pg_temp.u(101), p_payload))
$f$;
create function pg_temp.set_cat(p_user int, p_doc text, p_cat uuid, p_rev int, p_request uuid) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.set_purchase_category_v1(%L, %L, %L, %s, %L)::text',
                                       pg_temp.u(101), p_doc, p_cat, p_rev, p_request))
$f$;
-- the stored row of a purchase as the assertions compare it: everything the command must keep, and its category;
-- concat_ws drops a null, so a missing category id is written '-' or every field after it would shift left
create function pg_temp.row_of(p_doc text) returns text language sql stable as $f$
  select concat_ws('|', d.revision, d.state, d.category, coalesce(d.category_id::text, '-'), d.service_from, d.service_to, d.payer_kind,
                   d.payer_member_id, d.original_reference,
                   (select string_agg(l.description || ':' || l.gross_cents, ',' order by l.line_no)
                      from public.purchase_lines l where l.purchase_id = d.id))
    from public.purchase_documents d where d.id = p_doc::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'setcat' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Bills 5325', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"purchases": true, "expenseCategories": true}'),
  (pg_temp.u(102), 'Other 5325', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"purchases": true, "expenseCategories": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');

-- ── a draft another door saved with service dates and a member who paid it ──
select set_config('t.bill', pg_temp.draft(1, jsonb_build_object(
  'kind', 'bill', 'category_id', pg_temp.cat(101, 'supplies'), 'original_reference', 'PAPER-5325',
  'service_from', '2026-11-01', 'service_to', '2026-11-30', 'payer_kind', 'member', 'payer_member_id', pg_temp.u(202),
  'lines', jsonb_build_array(jsonb_build_object('description', 'Paper', 'gross_cents', 1200),
                             jsonb_build_object('description', 'Toner', 'gross_cents', 3400)))), false);
select set_config('t.id', current_setting('t.bill')::jsonb ->> 'purchase_id', false);
select is(pg_temp.row_of(current_setting('t.id')),
  '1|draft|supplies|' || pg_temp.cat(101, 'supplies') || '|2026-11-01|2026-11-30|member|' || pg_temp.u(202) || '|PAPER-5325|Paper:1200,Toner:3400',
  'the draft holds its dates, its payer and two lines under supplies');

-- ── the category changes, nothing else ──
select set_config('t.req', gen_random_uuid()::text, false);
select set_config('t.answer', pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'equipment'), 1, current_setting('t.req')::uuid), false);
select is(current_setting('t.answer')::jsonb ->> 'revision', '2', 'the answer carries the next revision: ' || current_setting('t.answer'));
select is(current_setting('t.answer')::jsonb ->> 'category_id', pg_temp.cat(101, 'equipment')::text, 'and the category now held');
select is(current_setting('t.answer')::jsonb ->> 'category', 'equipment', 'and its label (a built-in one has its code)');
select is(pg_temp.row_of(current_setting('t.id')),
  '2|draft|equipment|' || pg_temp.cat(101, 'equipment') || '|2026-11-01|2026-11-30|member|' || pg_temp.u(202) || '|PAPER-5325|Paper:1200,Toner:3400',
  'the readback keeps the service dates, the payer, the reference and the lines; only the category moved');

-- ── the request id replays ──
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'equipment'), 1, current_setting('t.req')::uuid),
  current_setting('t.answer'), 'the same request id with the same arguments answers what it answered');
select is(pg_temp.row_of(current_setting('t.id')) like '2|draft|equipment|%', true, 'and changes nothing a second time');
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'coffee'), 2, current_setting('t.req')::uuid),
  'ERR DKG30 {"reason": "request_changed"}', 'the same request id with another category is refused');

-- ── a stale revision ──
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'coffee'), 1, gen_random_uuid()),
  'ERR DK409 {"revision": 2}', 'a change read at an older revision is refused and names the revision held');
select is(pg_temp.row_of(current_setting('t.id')) like '2|draft|equipment|%', true, 'readback: the draft is as it was');

-- ── a category that is not the business's own to pick ──
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(102, 'coffee'), 2, gen_random_uuid()),
  'ERR DKX01 expense_category_unknown', 'a category of another business is refused');
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'scheduled'), 2, gen_random_uuid()),
  'ERR DKX01 expense_category_unknown', 'so is a retired one the draft does not hold');
select is(pg_temp.row_of(current_setting('t.id')) like '2|draft|equipment|%', true, 'readback: the draft is as it was');

-- ── who may ──
select is(pg_temp.set_cat(2, current_setting('t.id'), pg_temp.cat(101, 'coffee'), 2, gen_random_uuid()),
  'ERR DKN01', 'a member without managePurchases is refused');
select is(pg_temp.row_of(current_setting('t.id')) like '2|draft|equipment|%', true, 'readback: the draft is as it was');

-- ── none clears it; a category retired since is kept by the draft that holds it ──
select is(pg_temp.set_cat(1, current_setting('t.id'), null, 2, gen_random_uuid())::jsonb ->> 'category_id', null,
  'no category files the draft under none');
select is(pg_temp.row_of(current_setting('t.id')),
  '3|draft||-|2026-11-01|2026-11-30|member|' || pg_temp.u(202) || '|PAPER-5325|Paper:1200,Toner:3400',
  'readback: no category, the rest as saved');
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'other'), 3, gen_random_uuid())::jsonb ->> 'revision', '4',
  'the draft is filed under other');
update public.expense_categories set retired_at = now() where id = pg_temp.cat(101, 'other');
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'other'), 4, gen_random_uuid())::jsonb ->> 'revision', '5',
  'other, retired since, stays a category the draft may hold');

-- ── the purchase detail names the category ──
select is(pg_temp.run_as(1, format('select public.purchase_detail_v1(%L, %L) ->> ''category_id''', pg_temp.u(101), current_setting('t.id'))),
  pg_temp.cat(101, 'other')::text, 'the purchase detail names the category id the bill holds');

-- ── a bill that is no longer a draft ──
-- set as the table's owner: the decision itself is not what is tested here, only that a decided bill is not moved
update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u(201), decided_at = now()
 where id = current_setting('t.id')::uuid;
select is(pg_temp.set_cat(1, current_setting('t.id'), pg_temp.cat(101, 'coffee'), 5, gen_random_uuid()),
  'ERR DKD01 {"state": "approved"}', 'an approved bill is refused: it is booked under its category');
select is(pg_temp.row_of(current_setting('t.id')),
  '5|approved|other|' || pg_temp.cat(101, 'other') || '|2026-11-01|2026-11-30|member|' || pg_temp.u(202) || '|PAPER-5325|Paper:1200,Toner:3400',
  'readback: the approved bill keeps its category and its revision');

-- ── a member's receipt is not a bill ──
select set_config('t.receipt', pg_temp.draft(2, jsonb_build_object('kind', 'member_receipt', 'category_id', pg_temp.cat(101, 'coffee'),
  'lines', jsonb_build_array(jsonb_build_object('description', 'Beans', 'gross_cents', 900)))), false);
select is(pg_temp.set_cat(1, current_setting('t.receipt')::jsonb ->> 'purchase_id', pg_temp.cat(101, 'supplies'), 1, gen_random_uuid()),
  'ERR DKN01', 'a member''s receipt changes its category through its own save, not here');
select is(pg_temp.row_of(current_setting('t.receipt')::jsonb ->> 'purchase_id') like '1|draft|coffee|%', true,
  'readback: the receipt is as it was');

select * from finish();
rollback;
