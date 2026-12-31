-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What stopped outside and was told to nobody before (1569): documents nobody knows the accounting has right, notices of passes and rooms
-- that did not arrive, and memberships the home server refused: who is told, from when on, until when. Rolled back.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000a569' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of [p_sql] as user n, signed in with the second factor unless said otherwise, or ERR and the code
create function pg_temp.run_as(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- the lines of one source as user n: what, id, label, target and count of each
create function pg_temp.said(n int, p_source text) returns text language sql as $$
  select pg_temp.run_as(n, format($q$select coalesce(string_agg(concat_ws(':', x ->> 'what', x ->> 'id', x ->> 'label', x ->> 'target', x ->> 'count'), ',' order by x ->> 'since', x ->> 'what'), '')
    from jsonb_array_elements(public.stopped_outside_v1(%L, array[%L]) -> %L) x$q$, pg_temp.u(100), p_source, p_source));
$$;

insert into auth.users (id, email, email_confirmed_at)
  select pg_temp.u(n), 'nobody' || n || '@example.org', now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (pg_temp.u(100), 'Hafen', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), '{"sessions": true, "sessionNotices": true, "sessionPasses": true, "invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "moneyTab": true}');
-- 1 owns the business, 2 is a plain member, 3 and 4 are nobody here and operate the server
insert into public.members (id, workspace_id, user_id, status, is_owner)
  values (pg_temp.u(11), pg_temp.u(100), pg_temp.u(1), 'active', true),
         (pg_temp.u(12), pg_temp.u(100), pg_temp.u(2), 'active', false);
insert into public.platform_admins (user_id) values (pg_temp.u(3)), (pg_temp.u(4));
-- the rows below are made as they would stand, without the ways that lead to them
set local session_replication_role = replica;


-- ── documents nobody knows the accounting has right ──
insert into public.accounting_connections (id, workspace_id, company_id, issuer_site_id, target_id, auth_kind, status) values (pg_temp.u(60), pg_temp.u(100), pg_temp.u(100), pg_temp.u(62), 'xero', 'oauth2', 'connected');
insert into public.accounting_deliveries (id, workspace_id, company_id, connection_id, issuer_site_id, target_id, identity_key, idempotency_key, payload_sha256, period_from, period_to, document_id, document_kind, document_number, event_date, status, attempts, sent_at)
  values (pg_temp.u(61), pg_temp.u(100), pg_temp.u(100), pg_temp.u(60), pg_temp.u(62), 'xero', 'k-1', repeat('a', 64), repeat('b', 64), '2026-05-01', '2026-05-31', pg_temp.u(40), 'invoice', 'F-12', '2026-05-04', 'sent', 1, now() - interval '14 minutes');
select is(pg_temp.said(1, 'accountingUnclear'), '', 'a document sent 14 minutes ago raises no line');
update public.accounting_deliveries set sent_at = now() - interval '15 minutes' where id = pg_temp.u(61);
select is(pg_temp.said(1, 'accountingUnclear'), 'unclear:2026:F-12:1', 'one sent 15 minutes ago without an outcome does, with the year of its transfer');
update public.accounting_deliveries set sent_at = null, created_datetime = now() - interval '1 hour' where id = pg_temp.u(61);
select is(pg_temp.said(1, 'accountingUnclear'), 'unclear:2026:F-12:1', 'without a time of sending, the time it was made counts');
update public.accounting_deliveries set status = 'conflict', sent_at = now() where id = pg_temp.u(61);
select is(pg_temp.said(1, 'accountingUnclear'), 'unclear:2026:F-12:1', 'one without an answer, or whose copy differs, does at once');
select is(pg_temp.said(1, 'accountingTransfers'), '', 'and it is not counted among those that failed');
select is(pg_temp.said(2, 'accountingUnclear'), 'ERR DKN01', 'a member without the right is not told');
insert into public.accounting_deliveries (id, workspace_id, company_id, connection_id, issuer_site_id, target_id, identity_key, idempotency_key, payload_sha256, period_from, period_to, document_id, document_kind, document_number, event_date, status, attempts, sent_at)
  select pg_temp.u(62 + n), pg_temp.u(100), pg_temp.u(100), pg_temp.u(60), pg_temp.u(62), 'xero', 'k-' || (1 + n), repeat(n::text, 64), repeat('b', 64), '2025-12-01', '2025-12-31', pg_temp.u(40 + n), 'invoice', 'F-' || n, '2025-12-04', 'conflict', 1, now() - interval '1 day' from generate_series(1, 2) n;
select is(pg_temp.said(1, 'accountingUnclear'), 'unclear:2025:2,unclear:2026:F-12:1', 'each year is a line of its own, as the page shows one year');
update public.accounting_deliveries set status = 'failed', created_datetime = sent_at, modified_datetime = sent_at where workspace_id = pg_temp.u(100);
select is(pg_temp.said(1, 'accountingTransfers'), 'transfer:2025:2,transfer:2026:F-12:1', 'those that failed are told by year too');
select is(pg_temp.said(1, 'accountingUnclear'), '', 'and are not unclear');
update public.accounting_deliveries set status = 'conflict' where workspace_id = pg_temp.u(100);
update public.accounting_connections set status = 'expired' where id = pg_temp.u(60);
select is(pg_temp.said(1, 'accountingUnclear'), '', 'where the connection does not stand, its own line says so');
update public.accounting_connections set status = 'connected' where id = pg_temp.u(60);
update public.accounting_deliveries set status = 'acknowledged', acknowledged_at = now(), remote_id = 'R-1' where workspace_id = pg_temp.u(100);
select is(pg_temp.said(1, 'accountingUnclear'), '', 'one that "deliver" has settled is gone');

-- ── a notice that a pass ends ──
insert into public.session_entitlements (id, workspace_id, company_id, member_id, product_id, product, valid_from, valid_until, state, source_kind, granted_by_member_id)
  select pg_temp.u(70), pg_temp.u(100), pg_temp.u(100), pg_temp.u(12), pg_temp.u(71), '{"name": "Pass"}', t.day - 30, t.day, 'active', 'grant', pg_temp.u(11)
    from (select public.workspace_today(pg_temp.u(100))) t(day);
insert into public.session_notices (id, workspace_id, company_id, kind, entitlement_id, member_id, occasion, facts)
  select pg_temp.u(72), pg_temp.u(100), pg_temp.u(100), 'session_pass_ending', e.id, e.member_id, 'u' || e.valid_until, '{}' from public.session_entitlements e where e.id = pg_temp.u(70);
insert into public.session_notice_deliveries (id, workspace_id, company_id, notice_id, member_id, kind, channel, state, attempts)
  values (pg_temp.u(73), pg_temp.u(100), pg_temp.u(100), pg_temp.u(72), pg_temp.u(12), 'session_pass_ending', 'push', 'provider_accepted', 1);
delete from public.push_config;
insert into public.push_config (functions_url, anon_key) values ('https://push.example/functions/v1', 'x');
select is(pg_temp.said(1, 'passNotices'), '', 'a notice that left raises no line');
update public.session_notice_deliveries set state = 'failed' where id = pg_temp.u(73);
select is(pg_temp.said(1, 'passNotices'), 'passNotice:1', 'one that did not arrive does, with how many people');
select is(pg_temp.said(2, 'passNotices'), 'ERR DKN01', 'a member without the right is not told');
update public.session_notice_deliveries set state = 'unknown' where id = pg_temp.u(73);
select is(pg_temp.said(1, 'passNotices'), 'passNotice:1', 'so does one nobody knows of');
create temp table one_pass as select * from public.session_entitlements where id = pg_temp.u(70);
insert into public.session_entitlements (id, workspace_id, company_id, member_id, product_id, product, valid_from, valid_until, state, source_kind, granted_by_member_id)
  select pg_temp.u(74), workspace_id, company_id, member_id, product_id, product, valid_until, valid_until + 30, 'active', 'grant', granted_by_member_id from one_pass;
select is(pg_temp.said(1, 'passNotices'), '', 'a pass that was renewed raises none');
delete from public.session_entitlements where id = pg_temp.u(74);
update public.session_entitlements set valid_until = valid_until - 1 where id = pg_temp.u(70);
update public.session_notices n set occasion = 'u' || e.valid_until from public.session_entitlements e where n.id = pg_temp.u(72) and e.id = n.entitlement_id;
select is(pg_temp.said(1, 'passNotices'), '', 'one that has ended raises none');
update public.session_entitlements set valid_until = valid_until + 1 where id = pg_temp.u(70);
update public.session_notices n set occasion = 'u' || e.valid_until from public.session_entitlements e where n.id = pg_temp.u(72) and e.id = n.entitlement_id;
delete from public.push_config;
select is(pg_temp.said(1, 'passNotices'), '', 'where no push is set up nothing left, and nothing is said');
insert into public.push_config (functions_url, anon_key) values ('https://push.example/functions/v1', 'x');

-- ── a notice that a room was reserved ──
insert into public.session_practitioners (id, workspace_id, company_id, member_id, display_name) values (pg_temp.u(80), pg_temp.u(100), pg_temp.u(100), pg_temp.u(12), 'Ada');
insert into public.session_room_reservations (id, workspace_id, company_id, room_id, practitioner_id, purpose, state, starts_at, ends_at, occupied)
  select pg_temp.u(81), pg_temp.u(100), pg_temp.u(100), pg_temp.u(82), pg_temp.u(80), 'business', 'reserved', s.at, s.at + interval '1 hour', tstzrange(s.at, s.at + interval '1 hour', '[)')
    from (select (public.workspace_today(pg_temp.u(100)) + 3 + time '00:30') at time zone 'Europe/Berlin') s(at);
insert into public.session_notices (id, workspace_id, company_id, kind, room_reservation_id, member_id, occasion, revision, facts)
  select pg_temp.u(83), pg_temp.u(100), pg_temp.u(100), 'session_room_reserved', r.id, pg_temp.u(12), '1', 1, jsonb_build_object('room_id', r.room_id, 'starts_at', r.starts_at, 'ends_at', r.ends_at)
    from public.session_room_reservations r where r.id = pg_temp.u(81);
insert into public.session_notice_deliveries (id, workspace_id, company_id, notice_id, member_id, kind, channel, state, attempts)
  values (pg_temp.u(84), pg_temp.u(100), pg_temp.u(100), pg_temp.u(83), pg_temp.u(12), 'session_room_reserved', 'push', 'failed', 3);
select is(pg_temp.said(1, 'roomNotices'), 'roomNotice:' || (public.workspace_today(pg_temp.u(100)) + 3) || ':1', 'a room notice that did not arrive raises a line, with the day of the room as the business counts it');
select is(pg_temp.said(2, 'roomNotices'), 'ERR DKN01', 'a member without the right is not told');
update public.session_room_reservations set room_id = pg_temp.u(85) where id = pg_temp.u(81);
select is(pg_temp.said(1, 'roomNotices'), '', 'a room that was moved again raises none');
update public.session_room_reservations set room_id = pg_temp.u(82), state = 'cancelled', state_reason = 'cancelled', cancelled_at = now() where id = pg_temp.u(81);
select is(pg_temp.said(1, 'roomNotices'), '', 'a cancelled one raises none');
update public.session_room_reservations set state = 'reserved', state_reason = null, cancelled_at = null, starts_at = b.at - interval '1 hour', ends_at = b.at, occupied = tstzrange(b.at - interval '1 hour', b.at, '[)')
  from (select public.business_now(pg_temp.u(100))) b(at) where id = pg_temp.u(81);
update public.session_notices n set facts = jsonb_build_object('room_id', r.room_id, 'starts_at', r.starts_at, 'ends_at', r.ends_at) from public.session_room_reservations r where r.id = pg_temp.u(81) and n.id = pg_temp.u(83);
select is(pg_temp.said(1, 'roomNotices'), '', 'one that is over raises none');

-- ── a membership the home server refused ──
set local session_replication_role = origin;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer, oidc_provider) values ('oidc', 'https://p.test/auth/v1', 'custom:deskilo');
select public.operator_set_personal_home('unset');
select public.operator_set_installation_roles(array['workspace_host']);
select public.operator_set_personal_home('endpoint', 'https://p.test', 'sb_publishable_p_key_123');
select public.operator_set_federation_key(pg_temp.u(90), 'outbound', 'membership_fact', 'k1', repeat('m', 40));
delete from public.membership_fact_outbox;
delete from public.membership_fact_state;
-- the network id of the membership, which no answer may name
create function pg_temp.net() returns text language sql stable as $$ select public.installation_id() || ':' || pg_temp.u(100); $$;
-- the home server answers a message about person-n in revision [p_revision], asserted [p_ago] ago, with [p_code] and [p_body]; the queue reads it
create function pg_temp.answered(n int, p_revision bigint, p_code int, p_body text, p_ago interval default '20 minutes', p_status text default 'active') returns void language plpgsql as $f$
declare v_id bigint := 990000000 + (random() * 9000000)::bigint;
begin
  insert into net._http_response (id, status_code, content_type, headers, content, timed_out, created) values (v_id, p_code, 'application/json', '{}', p_body, false, now());
  insert into public.membership_fact_outbox (event_id, target_installation_id, issuer, subject, network_id, revision, status, asserted_at, valid_until, body, state, attempts, last_attempt_at, net_request_id)
    values (gen_random_uuid(), pg_temp.u(90), 'https://p.test/auth/v1', 'person-' || n, pg_temp.net(), p_revision, p_status, now() - p_ago, now() - p_ago + interval '15 minutes', '{}', 'sent', 1, now(), v_id);
  perform public.membership_fact_drain();
end $f$;
-- what the operator reads: server, ended or not, how many, and since how many minutes
create function pg_temp.refused() returns text language sql as $f$
  select pg_temp.run_as(3, $q$select coalesce(string_agg(concat_ws(' ', x ->> 'server', x ->> 'ended', x ->> 'count', round(extract(epoch from now() - (x ->> 'since')::timestamptz) / 60)), ',' order by x ->> 'ended'), '')
    from jsonb_array_elements(public.instance_refused_memberships_v1()) x$q$);
$f$;
-- user n settles every refusal that stands, with a note
create function pg_temp.settle(n int, p_note text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.instance_refused_statuses_settle_v1(%L::uuid[], %L)::text',
    (select array_agg(refusal_id) from public.membership_fact_state where refusal_id is not null), p_note));
$f$;
-- what the operator reads of the settled ones
create function pg_temp.settled() returns text language sql as $f$
  select pg_temp.run_as(3, $q$select coalesce(string_agg(concat_ws('|', x ->> 'server', x ->> 'kind', x ->> 'count', x ->> 'note', x ->> 'who'), ',' order by x ->> 'kind'), '')
    from jsonb_array_elements(public.instance_settled_statuses_v1()) x$q$);
$f$;
insert into public.membership_fact_state (issuer, subject, network_id, revision, status, last_asserted_at)
  select 'https://p.test/auth/v1', 'person-' || n, pg_temp.net(), 10, case when n = 3 then 'tombstone' else 'active' end, now() from generate_series(1, 3) n;
select is(pg_temp.refused(), '', 'nothing is said while nothing was refused');
select pg_temp.answered(1, 10, 422, '{"outcome": "unlinked_subject"}');
select is(pg_temp.refused() || (select count(*) from public.membership_fact_outbox), 'https://p.test false 1 00', 'a refused membership raises a line, also after its message is deleted');
select is(pg_temp.run_as(1, 'select public.instance_refused_memberships_v1()::text'), 'ERR P0001', 'nobody but the operator is told');
update public.membership_fact_state set refused_at = now() - interval '50 minutes' where subject = 'person-1';
create temp table one_refusal as select refusal_id from public.membership_fact_state where subject = 'person-1';
select pg_temp.answered(1, 10, 422, '{"outcome": "unlinked_subject"}', '2 minutes');
select pg_temp.answered(1, 10, 200, '{"outcome": "duplicate", "first_outcome": "unlinked_subject"}', '1 minute');
select is(pg_temp.refused() || (select r.refusal_id = s.refusal_id from one_refusal r, public.membership_fact_state s where s.subject = 'person-1'), 'https://p.test false 1 50true', 'refused again it is the same line, since the same time');
insert into public.membership_fact_outbox (event_id, target_installation_id, issuer, subject, network_id, revision, status, asserted_at, valid_until, body)
  values (gen_random_uuid(), pg_temp.u(90), 'https://p.test/auth/v1', 'person-1', pg_temp.net(), 10, 'active', now(), now() + interval '15 minutes', '{}');
select is(pg_temp.refused(), 'https://p.test false 1 50', 'while the next message waits the line stays');
delete from public.membership_fact_outbox;
select is(pg_temp.settle(3, ' ') || pg_temp.settle(1, 'by telephone'), 'ERR DKN02ERR P0001', 'settling takes a note and the operator');
select is(pg_temp.settle(3, 'by telephone') || ' ' || pg_temp.refused() || ' ' || pg_temp.settled(), '{"settled": 1}  https://p.test|membership|1|by telephone|nobody3', 'the operator settles it: the line goes, and the list says what it was');
select pg_temp.answered(1, 10, 422, '{"outcome": "unlinked_subject"}');
select is(pg_temp.refused() || pg_temp.settle(4, 'by letter') || pg_temp.settled(), '{"settled": 0}https://p.test|membership|1|by telephone|nobody3', 'refused again it stays settled, with its first note');
update public.membership_fact_state set revision = 11, status = 'paused' where subject = 'person-1';
select is(pg_temp.settled(), '', 'a newer one replaces it, and what was settled goes with it');
select pg_temp.answered(1, 10, 422, '{"outcome": "unlinked_subject"}');
select is(pg_temp.refused(), '', 'a late answer about the older one says nothing about the newer');
select pg_temp.answered(1, 11, 409, '{"outcome": "revision_conflict"}');
select is(pg_temp.refused(), 'https://p.test false 1 0', 'the newer one, refused, opens its own line');
select pg_temp.answered(1, 11, 200, '{"outcome": "renewed"}', '3 minutes');
select is(pg_temp.refused(), '', 'an acceptance ends it');
select pg_temp.answered(1, 11, 422, '{"outcome": "unlinked_subject"}', '4 minutes');
select is(pg_temp.refused(), '', 'an earlier message answered after it changes nothing');
select pg_temp.answered(2, 10, 200, format('{"outcome": %s}', to_json(o)), a * interval '1 minute' + interval '15 minutes') from unnest(array['applied', 'renewed', 'superseded', 'duplicate']) with ordinality t(o, a);
select is(pg_temp.refused(), '', 'no answer of an accepted membership is read as refused');

-- ── an ended membership, sent once ──
select pg_temp.answered(3, 10, 422, '{"outcome": "unlinked_subject"}', p_status => 'tombstone');
select is(pg_temp.refused(), '', 'an ended membership the home server does not hold raises no line');
select pg_temp.answered(3, 10, 422, '{"outcome": "expired_assertion"}', p_status => 'tombstone');
select is(pg_temp.refused() || (select count(*) from public.membership_fact_outbox where subject = 'person-3'), 'https://p.test true 1 00', 'one refused for another reason stands there after its message is deleted');
select ok(pg_temp.run_as(3, 'select public.instance_refused_memberships_v1()::text || public.instance_settled_statuses_v1()::text') !~ ('(person-|Hafen|auth/v1|^ERR|' || pg_temp.u(100) || ')'), 'no answer names a person or a business');
select pg_temp.settle(3, 'by letter');
select is(pg_temp.refused() || pg_temp.settled(), 'https://p.test|endedMembership|1|by letter|nobody3', 'settled, the list says that it was an ended one');

-- ── another home server ──
select pg_temp.answered(1, 11, 422, '{"outcome": "unlinked_subject"}', '2 minutes');
update public.membership_fact_state set refused_by_installation_id = pg_temp.u(91) where subject = 'person-1';
select is(pg_temp.refused(), '', 'what an earlier home server refused is not told of the present one');
update public.membership_fact_state set handled_at = now(), handled_note = 'by telephone' where subject = 'person-1';
select is(pg_temp.refused() || pg_temp.settled(), 'https://p.test|endedMembership|1|by letter|nobody3', 'nor is what was settled with it');
select pg_temp.answered(1, 11, 422, '{"outcome": "unlinked_subject"}', '1 minute');
select is(pg_temp.refused(), 'https://p.test false 1 0', 'the refusal of the present one opens a line, also where the earlier one was settled');
insert into public.membership_fact_outbox (event_id, target_installation_id, issuer, subject, network_id, revision, status, asserted_at, valid_until, body)
  values (gen_random_uuid(), pg_temp.u(91), 'https://p.test/auth/v1', 'person-2', pg_temp.net(), 10, 'active', now(), now() + interval '15 minutes', '{}');
select public.membership_fact_drain();
select is((select outcome from public.membership_fact_outbox where subject = 'person-2') || ' ' || pg_temp.refused(), 'home_changed https://p.test false 1 0', 'one for an earlier home server never left and is no refusal');

select * from finish();
rollback;
