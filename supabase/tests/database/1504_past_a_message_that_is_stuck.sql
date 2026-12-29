-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The jobs that send to other servers get past messages that are stuck. As many messages as one run takes stand at the front and
-- cannot be sent; one that can stands behind them. The first run sends none, the second sends the one behind. The same when there
-- is no key to send with. A message that was not sent counts no attempt. One whose row cannot be written at all ends no run.
-- For the status of persons, the facts and the pages about memberships, and the messages to linked businesses.
begin;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005733' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a run of a job as the scheduler makes it: how many it sent, or the code of the error that ended it
create function pg_temp.sent(p_job text) returns text language plpgsql as $f$
declare v jsonb;
begin
  execute format('select public.%I()', p_job) into v;
  return v ->> 'sent';
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
-- a message numbered up to t.stuck cannot be sent; one numbered t.rigid cannot be written at all
create function pg_temp.fault() returns trigger language plpgsql as $f$
declare v_n int := right(new.event_id::text, 3)::int;
begin
  if (new.state = 'sent' and v_n <= current_setting('t.stuck')::int) or v_n = current_setting('t.rigid')::int then
    raise exception 'this message cannot be sent' using errcode = '23514';
  end if;
  return new;
end $f$;
create function pg_temp.stuck(p_up_to int, p_rigid int default 0) returns void language sql as $f$
  select set_config('t.stuck', p_up_to::text, true), set_config('t.rigid', p_rigid::text, true)
$f$;
do $$ begin perform pg_temp.stuck(0); end $$;
create trigger zz_fault before update on public.identity_status_outbox for each row execute function pg_temp.fault();
create trigger zz_fault before update on public.membership_fact_outbox for each row execute function pg_temp.fault();
create trigger zz_fault before update on public.membership_snapshot_outbox for each row execute function pg_temp.fault();
-- how the last message stands, how many of those before it were tried, and how many attempts they count
create function pg_temp.behind(p_table text, p_last int) returns text language plpgsql as $f$
declare v text;
begin
  execute format('select (max(state) filter (where event_id = $1)) || '' '' || count(last_attempt_at) filter (where event_id < $1) || '' '' || sum(attempts) filter (where event_id < $1) from public.%I', p_table)
    into v using pg_temp.u(p_last);
  return v;
end $f$;
create function pg_temp.iss() returns text language sql as $$ select 'https://p5733.test/auth/v1' $$;

-- ── the status of persons: 200 in a run ──
do $$ begin
  perform public.operator_set_installation_roles(array['personal_home', 'workspace_host']);
  delete from public.identity_authority;
  insert into public.identity_authority (kind, issuer) values ('native', pg_temp.iss());
  perform public.operator_enrol_installation(pg_temp.u(9001), 'https://w5733.test', 'sb_publishable_w5733_key_123', array['workspace_host'], array['workspace@1']);
  perform public.operator_enrol_installation(pg_temp.u(9002), 'https://x5733.test', 'sb_publishable_x5733_key_123', array['workspace_host'], array['workspace@1']);
  perform public.operator_set_federation_key(pg_temp.u(9001), 'outbound', 'identity_status', 'k1', repeat('i', 40));
end $$;
alter table public.identity_status_outbox disable trigger protect_federation_history;
-- 201 messages, the last of them the newest and to a server there is a key for
create function pg_temp.statuses(p_target int) returns void language sql as $f$
  delete from public.identity_status_outbox;
  insert into public.identity_status_outbox (event_id, target_installation_id, issuer, subject, revision, status, issued_at, valid_until, body)
  select pg_temp.u(1000 + n), pg_temp.u(case when n > 200 then 9001 else p_target end), pg_temp.iss(), 's' || n, n, 'active',
         now() - make_interval(secs => 600 - n), now() + interval '10 minutes', '{}' from generate_series(1, 201) n;
$f$;
do $$ begin perform pg_temp.statuses(9001); perform pg_temp.stuck(200); end $$;
select is(pg_temp.sent('identity_status_drain') || ' ' || pg_temp.behind('identity_status_outbox', 1201), '0 pending 200 0',
          'a run full of statuses that cannot be sent: each was tried, none counts as sent');
select is(pg_temp.sent('identity_status_drain') || ' ' || pg_temp.behind('identity_status_outbox', 1201), '1 sent 200 0', 'the next run sends the one behind them');
do $$ begin perform pg_temp.stuck(0); end $$;
select is(pg_temp.sent('identity_status_drain'), '200', 'and all others once they can be sent');
do $$ begin perform pg_temp.statuses(9002); end $$;
select is(pg_temp.sent('identity_status_drain') || ' ' || pg_temp.behind('identity_status_outbox', 1201), '0 pending 200 0', 'the same for a server there is no key for');
select is(pg_temp.sent('identity_status_drain') || ' ' || pg_temp.behind('identity_status_outbox', 1201), '1 sent 200 0', 'the next run sends to the server there is one for');
select is((select string_agg(distinct o.outcome, ' ') from public.identity_status_outbox o where o.state = 'pending'), 'no_outbound_key', 'the others say what is missing');
do $$ begin perform pg_temp.statuses(9001); perform pg_temp.stuck(0, 1); end $$;
select is(pg_temp.sent('identity_status_drain') || ' ' || pg_temp.sent('identity_status_drain') || ' ' || pg_temp.behind('identity_status_outbox', 1201),
          '199 1 sent 199 199', 'a status whose row cannot be written at all ends no run');
do $$ begin perform pg_temp.stuck(0); end $$;

-- ── the facts and the pages about memberships ──
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('platform', null, 'federation.fact_drain_batch', '50'::jsonb, 'test');
do $$ begin
  delete from public.identity_authority;
  insert into public.identity_authority (kind, issuer, oidc_provider) values ('oidc', pg_temp.iss(), 'custom:deskilo');
  perform public.operator_set_personal_home('unset');
  perform public.operator_set_installation_roles(array['workspace_host']);
  perform public.operator_set_personal_home('endpoint', 'https://p5733.test', 'sb_publishable_p5733_key_123');
end $$;
-- the installation the facts go to
create function pg_temp.home() returns uuid language sql as $f$ select pg_temp.u(9003) $f$;
-- a key to send with, or one whose secret is gone
create function pg_temp.key_(p_there boolean) returns void language plpgsql as $f$
begin
  if p_there then
    perform public.operator_set_federation_key(pg_temp.home(), 'outbound', 'membership_fact', 'k' || (select count(*) + 1 from public.federation_keys), repeat('m', 40));
  else
    delete from vault.secrets where id in (select k.vault_secret_id from public.federation_keys k where k.purpose = 'membership_fact' and k.retired_at is null);
  end if;
end $f$;
create function pg_temp.facts() returns void language sql as $f$
  delete from public.membership_fact_outbox;
  insert into public.membership_fact_outbox (event_id, target_installation_id, issuer, subject, network_id, revision, status, asserted_at, valid_until, body)
  select pg_temp.u(2000 + n), pg_temp.home(), pg_temp.iss(), 'f' || n, public.installation_id() || ':' || pg_temp.u(n), n, 'active',
         now() - make_interval(secs => 600 - n), now() + interval '10 minutes', '{}' from generate_series(1, 51) n;
$f$;
create function pg_temp.pages() returns void language sql as $f$
  delete from public.membership_snapshot_outbox;
  insert into public.membership_snapshot_outbox (event_id, target_installation_id, snapshot_id, page, pages, watermark, entry_count, manifest_hash, asserted_at, valid_until, body)
  select pg_temp.u(3000 + n), pg_temp.home(), pg_temp.u(9900), n, 201, 1, 0, repeat('a', 64), now() - interval '5 minutes', now() + interval '10 minutes', '{}'
    from generate_series(1, 201) n;
$f$;
do $$ begin perform pg_temp.key_(true); perform pg_temp.facts(); perform pg_temp.stuck(50); end $$;
select is(pg_temp.sent('membership_fact_drain') || ' ' || pg_temp.behind('membership_fact_outbox', 2051), '0 pending 50 0', 'a run full of facts that cannot be sent');
select is(pg_temp.sent('membership_fact_drain') || ' ' || pg_temp.behind('membership_fact_outbox', 2051), '1 sent 50 0', 'the next run sends the one behind them');
do $$ begin perform pg_temp.key_(false); perform pg_temp.stuck(0); perform pg_temp.facts(); end $$;
select is(pg_temp.sent('membership_fact_drain') || ' ' || pg_temp.behind('membership_fact_outbox', 2051), '0 pending 50 0', 'without a key none is sent');
do $$ begin perform pg_temp.key_(true); end $$;
select is(pg_temp.sent('membership_fact_drain') || ' ' || pg_temp.behind('membership_fact_outbox', 2051), '50 sent 50 49', 'with one the first to go is the one that was not tried');
do $$ begin perform pg_temp.facts(); perform pg_temp.stuck(0, 1); end $$;
select is(pg_temp.sent('membership_fact_drain') || ' ' || pg_temp.sent('membership_fact_drain') || ' ' || pg_temp.behind('membership_fact_outbox', 2051),
          '49 1 sent 49 49', 'a fact whose row cannot be written at all ends no run');

do $$ begin perform pg_temp.pages(); perform pg_temp.stuck(200); end $$;
select is(pg_temp.sent('membership_snapshot_drain') || ' ' || pg_temp.behind('membership_snapshot_outbox', 3201), '0 pending 200 0', 'a run full of pages that cannot be sent');
select is(pg_temp.sent('membership_snapshot_drain') || ' ' || pg_temp.behind('membership_snapshot_outbox', 3201), '1 sent 200 0', 'the next run sends the page behind them');
do $$ begin perform pg_temp.key_(false); perform pg_temp.stuck(0); perform pg_temp.pages(); end $$;
select is(pg_temp.sent('membership_snapshot_drain') || ' ' || pg_temp.behind('membership_snapshot_outbox', 3201), '0 pending 200 0', 'without a key none is sent');
do $$ begin perform pg_temp.key_(true); end $$;
select is(pg_temp.sent('membership_snapshot_drain') || ' ' || pg_temp.behind('membership_snapshot_outbox', 3201), '200 sent 200 199', 'with one the first to go is the page that was not tried');
do $$ begin perform pg_temp.pages(); perform pg_temp.stuck(0, 1); end $$;
select is(pg_temp.sent('membership_snapshot_drain') || ' ' || pg_temp.sent('membership_snapshot_drain') || ' ' || pg_temp.behind('membership_snapshot_outbox', 3201),
          '199 1 sent 199 199', 'a page whose row cannot be written at all ends no run');

-- ── the order is found without sorting what waits ──
do $$ begin
  perform pg_temp.stuck(0);
  delete from public.identity_status_outbox;
  delete from public.membership_fact_outbox;
  delete from public.membership_snapshot_outbox;
  insert into public.identity_status_outbox (event_id, target_installation_id, issuer, subject, revision, status, issued_at, valid_until, body)
  select gen_random_uuid(), pg_temp.u(9001), pg_temp.iss(), 's' || n, n, 'active', now() - make_interval(secs => n), now() + interval '10 minutes', '{}' from generate_series(1, 20000) n;
  insert into public.membership_fact_outbox (event_id, target_installation_id, issuer, subject, network_id, revision, status, asserted_at, valid_until, body)
  select gen_random_uuid(), pg_temp.home(), pg_temp.iss(), 'f' || n, 'n' || n, n, 'active', now() - make_interval(secs => n), now() + interval '10 minutes', '{}' from generate_series(1, 20000) n;
  insert into public.membership_snapshot_outbox (event_id, target_installation_id, snapshot_id, page, pages, watermark, entry_count, manifest_hash, asserted_at, valid_until, body)
  select gen_random_uuid(), pg_temp.home(), pg_temp.u(9900), n, 20000, 1, 0, repeat('a', 64), now() - make_interval(secs => n), now() + interval '10 minutes', '{}' from generate_series(1, 20000) n;
  analyze public.identity_status_outbox;
  analyze public.membership_fact_outbox;
  analyze public.membership_snapshot_outbox;
end $$;
-- the plan of the statement a job takes its messages with, read out of the job itself
create function pg_temp.plan_(p_job text) returns text language plpgsql as $f$
declare v_query text := split_part(split_part(split_part(pg_get_functiondef(('public.' || p_job || '()')::regprocedure), '-- 3. send', 2), 'for v_row in ', 2), ' loop', 1); v_line text; v text := '';
begin
  for v_line in execute 'explain ' || v_query loop v := v || v_line || E'\n'; end loop;
  return v;
end $f$;
select is(pg_temp.plan_(j) ~ ('Index Scan using ' || i) and pg_temp.plan_(j) !~ 'Sort', true, j || ' reads its messages in the order of an index')
  from (values ('identity_status_drain', 'identity_status_outbox_waiting'), ('membership_fact_drain', 'membership_fact_outbox_turn'),
               ('membership_snapshot_drain', 'membership_snapshot_outbox_waiting')) t(j, i);

-- ── the messages to linked businesses: a lease that ran out ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'stuck-1@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values (pg_temp.u(101), 'Link', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1));
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('platform', null, 'instance.linked_servers', to_jsonb((select string_agg('https://b' || n || '.example.org', ' ') from generate_series(1, 9) n)), 'test');
insert into public.suppliers (id, workspace_id, supplier_number, name) select pg_temp.u(300 + n), pg_temp.u(101), 'S-' || n, 'Supplier ' || n from generate_series(1, 9) n;
insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, state, agreed_at, active_at, peer_origin, out_key_id, out_secret_id)
select pg_temp.u(400 + n), pg_temp.u(101), true, 'buyer', pg_temp.u(300 + n), 'active', now(), now(), 'https://b' || n || '.example.org', 'k', gen_random_uuid() from generate_series(1, 9) n;
insert into public.business_outbox (event_id, workspace_id, link_id, generation, kind, body, sequence, next_attempt_at)
select pg_temp.u(500 + n), pg_temp.u(101), pg_temp.u(400 + n), 1, 'order.sent', '{}', 1, now() - make_interval(mins => 30 - n) from generate_series(1, 9) n;
-- one run whose eight workers each take a message and end before they book the answer; the leases run out
create function pg_temp.workers() returns text language plpgsql as $f$
declare v text;
begin
  select string_agg(right(public.business_outbox_take(60) ->> 'event_id', 1), '' order by n) into v from generate_series(1, 8) n;
  update public.business_outbox set lease_until = now() - make_interval(secs => 30) where state = 'sending';
  return v;
end $f$;
select is(pg_temp.workers(), '12345678', 'eight messages are taken, and no answer is booked');
select is(right(public.business_outbox_take(60) ->> 'event_id', 1), '9', 'the next run begins with the one behind them');
select is(right(public.business_outbox_take(60) ->> 'event_id', 1), '1', 'then come those whose lease ran out');
select is((select count(*)::int from public.business_outbox b where b.next_attempt_at > now()), 0, 'whose time to be sent did not change');
do $$ begin insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'moving_away'); end $$;
select is(public.business_outbox_take(60), null, 'a message of a business at rest is not taken');
do $$ begin delete from public.businesses_at_rest; end $$;
select is(right(public.business_outbox_take(60) ->> 'event_id', 1), '2', 'and comes in its turn once the business goes on');

select * from finish();
rollback;
