-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The person's own calendar, and their calendar address: the work of a project that was given to them, the invoices they
-- look after for somebody, and what is still to pay on a due day. Each also after the right, the assignment or the grant
-- is taken away. Rolled back.
begin;
select plan(41);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00000725' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.d(n int) returns date language sql stable as $$ select (now() at time zone 'Europe/Paris')::date + n $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'given725-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Builders 725', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "projectTime": true}',
   '{"admin": ["issueInvoices", "recordProjectTime"], "member": ["recordProjectTime"]}'),
  (pg_temp.u(102), 'Seller 725', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true}', '{}');
-- 2 is on the team, 3 reads the whole book and is on the team too, 4 is on the team like 2; in the other business 2 is a member
-- and looks after the invoices of two customers
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(221), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(222), pg_temp.u(102), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.members (id, workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(210), pg_temp.u(101), null, false, 'customer', 'delegated', 0, 'blocked'),
  (pg_temp.u(231), pg_temp.u(102), null, false, 'customer', 'delegated', 0, 'blocked'),
  (pg_temp.u(232), pg_temp.u(102), null, false, 'customer', 'delegated', 0, 'blocked'),
  (pg_temp.u(233), pg_temp.u(102), null, false, 'customer', 'delegated', 0, 'blocked');
insert into public.billing_parties (workspace_id, member_id, company, first_name, last_name) values
  (pg_temp.u(102), pg_temp.u(231), '', 'Rose', 'Martin'), (pg_temp.u(102), pg_temp.u(232), 'Old Mill', '', '')
  on conflict (member_id) do update set company = excluded.company, first_name = excluded.first_name, last_name = excluded.last_name;
insert into public.billing_access_grants (workspace_id, financial_subject_id, purpose, code, request_id, inviter_user_id,
                                          invited_at, expires_at, principal_user_id, accepted_at)
select pg_temp.u(102), pg_temp.u(s), 'billing_documents', 'given725-' || s, gen_random_uuid(), pg_temp.u(1), now(), now() + make_interval(days => 7), pg_temp.u(2), now()
  from unnest(array[231, 232]) s;

insert into public.freelance_projects (id, workspace_id, customer, title, starts, ends) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(210), 'House extension', pg_temp.d(-20), pg_temp.d(20));
insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, at_time, minutes, sell, place, review) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Carpenter', pg_temp.u(202), pg_temp.d(-20), null, 60, 80, null, null),
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Planner', pg_temp.u(203), pg_temp.d(-20), null, 60, 90, null, null),
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Painter', pg_temp.u(204), pg_temp.d(-20), null, 60, 70, null, null),
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(401), 'Event', 'Site visit', pg_temp.u(202), pg_temp.d(4), (pg_temp.d(4) + time '09:00') at time zone 'Europe/Paris', 90, null, '3 rue du Port', null),
  (pg_temp.u(312), pg_temp.u(101), pg_temp.u(401), 'Event', 'Handover', pg_temp.u(202), pg_temp.d(5), null, 60, null, null, null),
  (pg_temp.u(313), pg_temp.u(101), pg_temp.u(401), 'Event', 'Plans', pg_temp.u(203), pg_temp.d(5), null, 60, null, null, null),
  (pg_temp.u(314), pg_temp.u(101), pg_temp.u(401), 'Event', 'Colours', pg_temp.u(204), pg_temp.d(5), null, 60, null, null, null),
  (pg_temp.u(321), pg_temp.u(101), pg_temp.u(401), 'Time', 'Walls', pg_temp.u(202), pg_temp.d(-3), null, 60, 80, null, null),
  (pg_temp.u(322), pg_temp.u(101), pg_temp.u(401), 'Time', 'Roof', pg_temp.u(202), pg_temp.d(-2), null, 60, 80, null, 'awaiting'),
  (pg_temp.u(323), pg_temp.u(101), pg_temp.u(401), 'Time', 'Refused', pg_temp.u(202), pg_temp.d(-2), null, 60, 80, null, 'returned');

-- an invoice of the seller with its due day, called by what happened to it
create function pg_temp.bill(n int, p_subject int, p_title text, p_cents int, p_of int default null) returns void language sql as $$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at, kind, source, service_date, due_on, credit_of_invoice_id)
  values (pg_temp.u(n), pg_temp.u(102), pg_temp.u(p_subject), pg_temp.u(221), 'G-' || n, p_title, '[]'::jsonb, p_cents, 'EUR', 'P', 'Seller 725', 'O',
          'sig', now() - make_interval(days => 4), 'full', 'standalone', pg_temp.d(-4), pg_temp.d(6), pg_temp.u(p_of));
$$;
create function pg_temp.pays(n int, p_cents int, p_status text default 'confirmed', p_given_up boolean default false) returns void language sql as $$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, note, by_name, writeoff_at)
  values (pg_temp.u(102), pg_temp.u(n), p_cents, 'under_accepted', p_status, 'fixture', 'O', case when p_given_up then now() end);
$$;
-- one more payment for an invoice partly paid, which waits for its approval
create function pg_temp.pays_more(n int, p_cents int) returns void language plpgsql as $f$
declare v_ledger uuid; v_event uuid;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
  values (pg_temp.u(102), pg_temp.u(231), 'credit', 'payment', p_cents, 'Transfer', to_char(pg_temp.d(0), 'YYYY-MM'), 'explicit') returning id into v_ledger;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u(102), 'invoice_payment', 'submitted', pg_temp.u(221), pg_temp.u(231), '{"additional": true}', 'pending') returning id into v_event;
  insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name, event_id)
  values (pg_temp.u(102), pg_temp.u(n), v_ledger, p_cents, 'under_accepted', '', 'O', v_event);
end $f$;
select pg_temp.bill(501, 231, 'Open', 10000), pg_temp.bill(502, 231, 'Part paid', 10000), pg_temp.bill(503, 231, 'Paid', 10000),
       pg_temp.bill(504, 231, 'Waits', 10000), pg_temp.bill(505, 231, 'Rest waits', 10000), pg_temp.bill(506, 231, 'Some of it waits', 10000),
       pg_temp.bill(507, 231, 'Credited', 10000), pg_temp.bill(508, 231, 'Rest given up', 10000);
select pg_temp.bill(509, 231, 'Credit note', -3000, 507), pg_temp.bill(510, 232, 'Mill', 2500), pg_temp.bill(511, 233, 'Of somebody else', 900),
       pg_temp.bill(512, 222, 'Their own', 700);
select pg_temp.pays(502, 6000), pg_temp.pays(503, 10000), pg_temp.pays(504, 10000, 'pending'), pg_temp.pays(505, 6000), pg_temp.pays(506, 6000),
       pg_temp.pays(508, 6000, 'confirmed', true);
select pg_temp.pays_more(505, 4000), pg_temp.pays_more(506, 1000);

create function pg_temp.cal(n int) returns jsonb language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  return public.me_calendar_v1(now() - make_interval(days => 30), now() + make_interval(days => 30), null, null, 500) -> 'items';
end $f$;
create function pg_temp.projects(n int) returns text[] language sql as $$
  select coalesce(array_agg(i ->> 'title' order by (i ->> 'title') collate "C"), '{}') from jsonb_array_elements(pg_temp.cal(n)) i where i ->> 'kind' = 'project'
$$;
create function pg_temp.due(p_title text) returns text language sql as $$
  select string_agg((i ->> 'state') || ' ' || coalesce(i ->> 'amount_minor', '-'), ',') from jsonb_array_elements(pg_temp.cal(2)) i
   where i ->> 'kind' = 'invoice_due' and i ->> 'title' = p_title
$$;
create function pg_temp.whose() returns text[] language sql as $$
  select coalesce(array_agg(distinct concat_ws(' ', i ->> 'billed_as', i ->> 'member') collate "C"), '{}') from jsonb_array_elements(pg_temp.cal(2)) i
   where i ->> 'kind' in ('invoice', 'invoice_due')
$$;

-- ── the work that was given ──────────────────────────────────────────────
select is(pg_temp.projects(2), array['Handover', 'Roof', 'Site visit', 'Walls'], 'named in a project without the right to invoice');
select is((select i - array['at', 'until', 'day', 'about', 'role', 'number', 'currency'] from jsonb_array_elements(pg_temp.cal(2)) i where i ->> 'title' = 'Site visit'),
  jsonb_build_object('kind', 'project', 'id', pg_temp.u(401), 'business_id', pg_temp.u(101), 'business', 'Builders 725', 'member', true, 'title', 'Site visit',
    'state', 'entry', 'amount_minor', null, 'key', 'project:' || pg_temp.u(311), 'all_day', false, 'place', '3 rue du Port', 'own', true,
    'invoice_id', null, 'billed_as', null), 'with its place, its business and its project');
select is((select (i ->> 'until')::timestamptz - (i ->> 'at')::timestamptz from jsonb_array_elements(pg_temp.cal(2)) i where i ->> 'title' = 'Site visit'),
  make_interval(mins => 90), 'at its hour, for its minutes');
select is((select (i ->> 'all_day') || ' ' || (i ->> 'day') from jsonb_array_elements(pg_temp.cal(2)) i where i ->> 'title' = 'Handover'),
  'true ' || pg_temp.d(5), 'or on its day');
select is((select array_agg(distinct k collate "C") from jsonb_array_elements(pg_temp.cal(2)) i, jsonb_object_keys(i) k where k ~ 'sell|cost|price|rate|customer|note|supplier'),
  null, 'no key of a price, a rate, a customer or a note');
select ok(pg_temp.cal(2)::text !~ 'House extension|"80|Carpenter|Colours|Plans', 'nor a word of the project, the team or the others');
select is(pg_temp.projects(3), array['Colours', 'Handover', 'House extension', 'House extension', 'Plans', 'Site visit', 'Walls'],
  'who reads the book sees it, and an entry they are named in once');
select is((select count(distinct i ->> 'key') from jsonb_array_elements(pg_temp.cal(3)) i where i ->> 'kind' = 'project'), 7::bigint, 'each under a key of its own');
select is((select count(*) from jsonb_array_elements(pg_temp.cal(3)) i where (i ->> 'own')::boolean or i ->> 'place' is not null), 0::bigint, 'as the book says it');

-- ── across the night the clock changes ───────────────────────────────────
update public.freelance_projects set ends = '2027-12-31' where id = pg_temp.u(401);
insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, at_time, minutes) values
  (pg_temp.u(331), pg_temp.u(101), pg_temp.u(401), 'Event', 'Night watch', pg_temp.u(202), '2027-03-28', '2027-03-28 01:30+01', 120),
  (pg_temp.u(332), pg_temp.u(101), pg_temp.u(401), 'Event', 'Long day', pg_temp.u(202), '2027-03-28', null, 60);
create function pg_temp.night(p_title text) returns jsonb language plpgsql as $f$
begin
  perform pg_temp.cal(2);
  return (select i from jsonb_array_elements(public.me_calendar_v1('2027-03-27 00:00+01', '2027-03-30 00:00+02') -> 'items') i where i ->> 'title' = p_title);
end $f$;
select is((select array[(i ->> 'at')::timestamptz, (i ->> 'until')::timestamptz] from pg_temp.night('Night watch') i),
  array['2027-03-28 00:30+00', '2027-03-28 02:30+00']::timestamptz[], 'two hours are two hours when the clock goes forward');
select is((select (i ->> 'day') || ' ' || (i ->> 'all_day') from pg_temp.night('Long day') i), '2027-03-28 true', 'and that day is one day');
delete from public.project_entries where id in (pg_temp.u(331), pg_temp.u(332));

-- ── whose invoices ───────────────────────────────────────────────────────
select is(pg_temp.whose(), array['Old Mill true', 'Rose Martin true'], 'two grants and a membership in one business');
select is((select count(*) from jsonb_array_elements(pg_temp.cal(2)) i where i ->> 'kind' = 'invoice'), 10::bigint, 'each invoice once');
select is((select count(*) from jsonb_array_elements(pg_temp.cal(2)) i where i ->> 'title' in ('Of somebody else', 'Their own')), 0::bigint,
  'not one of somebody else, nor their own as a member');
select is((select distinct i ->> 'invoice_id' from jsonb_array_elements(pg_temp.cal(2)) i where i ->> 'title' = 'Mill'), pg_temp.u(510)::text, 'a date names its invoice');

-- ── what is still to pay ─────────────────────────────────────────────────
select is(pg_temp.due('Open'), 'due 10000', 'nothing paid: the whole');
select is(pg_temp.due('Part paid'), 'due 4000', 'EUR 100, of which EUR 60 paid: 40');
select is(pg_temp.due('Paid'), 'paid -', 'paid in full: the day stays and asks for nothing');
select is(pg_temp.due('Waits'), 'waiting -', 'a payment that waits is not asked for again');
select is(pg_temp.due('Rest waits'), 'waiting -', 'nor a further one');
select is(pg_temp.due('Some of it waits'), 'due 3000', 'what no payment covers is still to pay');
select is(pg_temp.due('Credited'), 'due 7000', 'credited in part: the rest');
select is(pg_temp.due('Rest given up'), 'paid -', 'given up in part: nothing more');
select is(pg_temp.due('Credit note'), 'paid -', 'a credit note asks for nothing');
select is((select i ->> 'amount_minor' from jsonb_array_elements(pg_temp.cal(2)) i where i ->> 'kind' = 'invoice' and i ->> 'title' = 'Part paid'), '10000',
  'the day it was issued keeps its amount');
select is((select string_agg(x ->> 'amount_minor', ',') from (select public.me_calendar_page(pg_temp.u(2), now() + make_interval(days => 1), now() + make_interval(days => 9), null, null, 500) p) q,
   jsonb_array_elements(q.p -> 'items') x where x ->> 'title' in ('Part paid', 'Mill')), '4000,2500', 'the same page after page');

-- ── the calendar address ─────────────────────────────────────────────────
insert into public.me_calendar_feeds (user_id, token_hash, detail, busy_label)
select pg_temp.u(n), encode(extensions.digest(repeat(n::text, 64), 'sha256'), 'hex'), 'full', 'Busy' from unnest(array[2, 3]) n;
create function pg_temp.feed(n int) returns jsonb language sql as $$ select public.me_calendar_feed_read_v1(repeat(n::text, 64)) -> 'items' $$;
create function pg_temp.fed(n int) returns text[] language sql as $$
  select coalesce(array_agg(i ->> 'title' order by (i ->> 'title') collate "C"), '{}') from jsonb_array_elements(pg_temp.feed(n)) i where i ->> 'kind' = 'project'
$$;
-- the project ends within both periods again: the address reaches further ahead than the calendar asked for here
update public.freelance_projects set ends = pg_temp.d(20) where id = pg_temp.u(401);
select is(pg_temp.fed(2), pg_temp.projects(2), 'the address gives the same work');
select is(pg_temp.fed(3), pg_temp.projects(3), 'and to who reads the book the same as the calendar');
select is((select i ->> 'uid' from jsonb_array_elements(pg_temp.feed(3)) i where i ->> 'title' = 'Site visit'),
  encode(extensions.digest('deskilo-me|project:' || pg_temp.u(311), 'sha256'), 'hex') || '@deskilo.app', 'under the name it always had');
select is((select i ->> 'place' from jsonb_array_elements(pg_temp.feed(2)) i where i ->> 'title' = 'Site visit'), '3 rue du Port', 'with the place');
select is((select array_agg(distinct k collate "C") from jsonb_array_elements(pg_temp.feed(2)) i, jsonb_object_keys(i) k),
  array['all_day', 'business', 'day', 'end', 'kind', 'number', 'place', 'start', 'title', 'uid'], 'and nothing else: no amount, no state');
select ok(pg_temp.feed(2)::text !~ 'Rose|Martin|Old Mill|4000|10000', 'not whose invoice it is, nor how much');
update public.me_calendar_feeds set detail = 'busy' where user_id = pg_temp.u(2);
select is((select array_agg(distinct i ->> 'title') from jsonb_array_elements(pg_temp.feed(2)) i), array['Busy'], 'busy times say no word of it');

-- ── what is taken away ───────────────────────────────────────────────────
update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = pg_temp.u(1) where financial_subject_id = pg_temp.u(232);
select is(pg_temp.whose(), array['Rose Martin true'], 'a grant taken back: its invoices are gone, the others stay');
update public.members set status = 'exited' where id = pg_temp.u(222);
select is(pg_temp.whose(), array['Rose Martin false'], 'and stay when the person is no longer a member there');
delete from public.project_entries where id = pg_temp.u(301);
select is(pg_temp.projects(2), array['Roof', 'Walls'], 'off the team: the time they recorded stays theirs');
update public.project_entries set worker = pg_temp.u(204) where id = pg_temp.u(311);
select is(pg_temp.projects(4), array['Colours', 'Site visit'], 'given to somebody else: it is on their calendar');
update public.workspaces set role_permissions = '{"admin": ["recordProjectTime"], "member": []}' where id = pg_temp.u(101);
select is(pg_temp.projects(4), '{}'::text[], 'without the right to record time there is none');
select is(pg_temp.projects(3), array['Plans'], 'without the right to invoice, their own work is left');
update public.workspaces set feature_flags = '{"standaloneInvoicing": true, "projectTime": false}' where id = pg_temp.u(101);
select is(pg_temp.projects(3), '{}'::text[], 'nor when the business does not use it');

select is((select array_agg(has_function_privilege(r, f, 'execute')) from unnest(array['anon', 'authenticated']) r,
   unnest(array['public.project_own_work(uuid)', 'public.project_own_work_closed(uuid)']) f), array[false, false, false, false], 'nobody asks the inner functions');

select * from finish();
rollback;
