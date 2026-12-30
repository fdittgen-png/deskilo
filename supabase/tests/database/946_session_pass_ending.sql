-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3639 (studio S10, "your pass ends soon"): a holder is told once that their pass ends soon, when its last day comes
-- within sessions.pass_ending_lead_days of the business's today -- once per holding and end, also when the queue runs
-- again. A pass far from its end, a pass used up and the pass of a person without an account are told nothing. Just
-- before the send the job judges again: a pass renewed since (a later one of the same product, even waiting for its
-- payment) and a pass extended since (its end moved) are dropped as superseded, a kind the holder turned off is dropped
-- as declined. A sent notice is one account entry naming the holding, read only by its holder, and running the job again
-- adds nothing. The choice is offered only while the business sells passes; nothing is queued with passes off. Rolled
-- back.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009463' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the state of the pass notices about holding [p_e], sorted
create function pg_temp.notices(p_e int) returns text language sql as $f$
  select coalesce(string_agg(state || coalesce(':' || dropped_reason, ''), ',' order by state), 'none')
    from public.session_notices where entitlement_id = pg_temp.u(p_e) and kind = 'session_pass_ending'
$f$;
-- holding [p_e] of member [p_member], of product [p_product], with [p_left] sessions left, ending [p_days] days from the
-- business's today
create function pg_temp.hold(p_e int, p_member int, p_product int, p_left int, p_days int, p_state text default 'active')
returns void language sql as $f$
  insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from,
                                           valid_until, state, source_kind, granted_by_member_id, grant_reason)
  select pg_temp.u(p_e), pg_temp.u(101), pg_temp.u(p_member), p.id,
         jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'validity_days', p.validity_days,
                            'category_ids', '[]'::jsonb, 'revision', p.revision),
         p_left, public.workspace_today(pg_temp.u(101)) - 60, public.workspace_today(pg_temp.u(101)) + p_days, p_state,
         'grant', pg_temp.u(201), 'test'
    from public.session_entitlement_products p where p.id = pg_temp.u(p_product)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$
begin
  -- no push configured on this installation: the account entry is what is checked here
  delete from public.push_config;
end
$setup$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pass9463-' || n || '@example.test',
       '', now(), now(), now() from unnest(array[1, 2, 3, 5]) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Passes', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionNotices": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
-- 202 Ben, 203 Cleo and 205 Dan have an account; 204 is a customer of the counter without one
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), case when n = 4 then null else pg_temp.u(n) end, n = 1, n = 1, 'active', '2026-01-01'
  from unnest(array[1, 2, 3, 4, 5]) n;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(601), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, 12000, 'EUR'),
  (pg_temp.u(602), pg_temp.u(101), 'session_pass', 'Five classes', 5, 90, 6500, 'EUR'),
  (pg_temp.u(603), pg_temp.u(101), 'trial', 'Trial', 1, 30, 1500, 'EUR');
-- the lead time is the default seven days
do $$ begin perform pg_temp.hold(711, 202, 601, 2, 3); end $$;   -- Ben's ten classes end in three days: told
do $$ begin perform pg_temp.hold(712, 202, 603, 1, 30); end $$;  -- his trial in thirty: not yet
do $$ begin perform pg_temp.hold(713, 202, 602, 0, 2); end $$;   -- his five classes are used up: nothing to warn about
do $$ begin perform pg_temp.hold(714, 203, 601, 4, 3); end $$;   -- Cleo's ten classes end in three days; she renews before the send
do $$ begin perform pg_temp.hold(716, 204, 601, 3, 3); end $$;   -- the counter customer has no account to be told in
do $$ begin perform pg_temp.hold(717, 205, 601, 3, 4); end $$;   -- Dan's ten classes end in four days; he turns the notice off
do $$ begin perform pg_temp.hold(718, 205, 603, 1, 2); end $$;   -- his trial ends in two; a freeze moves its end before the send

-- ── queued once, for the passes near their end ─────────────────────────────────────────────────────────────────────
select is((public.session_pass_endings_queue() ->> 'queued')::int, 4, 'the queue takes the four passes whose end is near');
select is((public.session_pass_endings_queue() ->> 'queued')::int, 0, 'and run again it takes none');
select is(pg_temp.notices(711) || '/' || pg_temp.notices(714) || '/' || pg_temp.notices(717) || '/' || pg_temp.notices(718),
  'queued/queued/queued/queued', 'one notice for each, written once');
select ok((select n.session_id is null and n.booking_id is null and n.member_id = pg_temp.u(202)
                  and n.occasion = 'u' || (public.workspace_today(pg_temp.u(101)) + 3)
                  and n.facts ->> 'pass' = 'Ten classes' and n.due_at <= now()
             from public.session_notices n where n.entitlement_id = pg_temp.u(711)),
  'the notice names the holding, its holder, its end and its name, and no session; it is due at once');
select is(pg_temp.notices(712) || '/' || pg_temp.notices(713) || '/' || pg_temp.notices(716), 'none/none/none',
  'a pass far from its end, a pass used up and a holder without an account are told nothing');
select throws_ok($$insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion)
                   values (pg_temp.u(101), 'session_pass_ending', null, null, pg_temp.u(202), 'x')$$,
  '23514', null, 'a notice about a pass always names its holding');

-- ── renewed, turned off, extended: the job judges again ───────────────────────────────────────────────────────────
do $$ begin perform pg_temp.hold(715, 203, 601, 10, 183, 'pending'); end $$;
select is(pg_temp.run_as(5, format('select public.session_notice_choice_set_v1(%L, %L, false)::text', pg_temp.u(101),
                                   'session_pass_ending'))::jsonb,
  '[{"kind": "session_booked", "enabled": true}, {"kind": "session_reminder", "enabled": true},
    {"kind": "session_pass_ending", "enabled": false}]'::jsonb,
  'a holder is offered the end of a pass and turns it off');
update public.session_entitlements set valid_until = valid_until + 10, revision = revision + 1 where id = pg_temp.u(718);
select lives_ok($$select public.session_notices_dispatch()$$, 'Cleo renewed, Dan said no, his trial was frozen; the job runs');
select is(pg_temp.notices(711) || '/' || pg_temp.notices(714) || '/' || pg_temp.notices(717) || '/' || pg_temp.notices(718),
  'sent/dropped:superseded/dropped:declined/dropped:superseded',
  'the pass still ending is sent; a renewed or extended one superseded, one turned off declined');
select is((select string_agg(channel || ':' || state, ',' order by channel) from public.session_notice_deliveries
            where notice_id = (select id from public.session_notices where entitlement_id = pg_temp.u(711))),
  'feed:delivered,push:failed', 'its account entry is delivered whatever the push did');
select is(pg_temp.run_as(2, format(
            'select string_agg(payload ->> %L || %L || (payload ->> %L) || %L || (payload ->> %L), %L) from public.events where type = %L',
            'entitlement_id', '|', 'pass', '|', 'valid_until', ',', 'session_pass_ending')),
  pg_temp.u(711)::text || '|Ten classes|' || (public.workspace_today(pg_temp.u(101)) + 3)::text,
  'Ben reads one account entry, naming the holding, its name and its last day');
select is(pg_temp.run_as(3, format('select count(*)::text from public.events where type = %L', 'session_pass_ending')), '0',
  'nobody else reads it');
select lives_ok($$select public.session_notices_dispatch()$$, 'the job runs again');
select is((select count(*)::int from public.events where type = 'session_pass_ending'), 1, 'and adds no second entry');
select is(pg_temp.notices(714) || '/' || pg_temp.notices(718), 'dropped:superseded/dropped:superseded',
  'a renewed pass is not queued again, nor an extended one before its new end is near');

-- ── a pass that ends today is still told; one already over is not ────────────────────────────────────────────────
do $$ begin perform pg_temp.hold(719, 202, 602, 3, 0); end $$;
select is((public.session_pass_endings_queue() ->> 'queued')::int, 1, 'a pass whose last day is today is queued');
update public.session_entitlements set valid_until = valid_from where id = pg_temp.u(719);
update public.session_notices set occasion = 'u' || (public.workspace_today(pg_temp.u(101)) - 60)
 where entitlement_id = pg_temp.u(719);
select lives_ok($$select public.session_notices_dispatch()$$, 'its end moves into the past; the job runs');
select is(pg_temp.notices(719), 'dropped:lapsed', 'a pass already over is not told');

-- ── nothing while the business sells no passes ────────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": false}' where id = pg_temp.u(101);
do $$ begin perform pg_temp.hold(720, 202, 602, 3, 1); end $$;
select is((public.session_pass_endings_queue() ->> 'queued')::int, 0, 'with passes off nothing is queued');
select is(jsonb_array_length(pg_temp.run_as(2, format('select public.session_notice_choices_v1(%L)::text', pg_temp.u(101)))::jsonb), 2,
  'and the end of a pass is not offered');

select * from finish();
rollback;
