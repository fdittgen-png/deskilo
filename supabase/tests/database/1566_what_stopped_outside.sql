-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What stopped halfway outside DesKilo (1566): who is told of it, from when on, until when; and a refused status message that the
-- operator sends again as it is. Rolled back.
begin;
select plan(47);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000a564' || lpad(n::text, 4, '0'))::uuid;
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
-- the lines of one source as user n: what, label, amount and count of each
create function pg_temp.said(n int, p_source text) returns text language sql as $$
  select pg_temp.run_as(n, format($q$select coalesce(string_agg(concat_ws(':', x ->> 'what', x ->> 'label', x ->> 'minor', x ->> 'count'), ',' order by x ->> 'since', x ->> 'what'), '')
    from jsonb_array_elements(public.stopped_outside_v1(%L, array[%L]) -> %L) x$q$, pg_temp.u(100), p_source, p_source));
$$;

insert into auth.users (id, email, email_confirmed_at)
  select pg_temp.u(n), 'stopped' || n || '@example.org', now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
  values (pg_temp.u(100), 'Hafen', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1));
-- 1 owns the business, 2 is a plain member, 3 and 4 are nobody here and operate the server
insert into public.members (id, workspace_id, user_id, status, is_owner)
  values (pg_temp.u(11), pg_temp.u(100), pg_temp.u(1), 'active', true),
         (pg_temp.u(12), pg_temp.u(100), pg_temp.u(2), 'active', false);
insert into public.platform_admins (user_id) values (pg_temp.u(3)), (pg_temp.u(4));
-- the rows below are made as they would stand, without the ways that lead to them
set local session_replication_role = replica;

-- ── a card payment at the till ──
insert into public.counter_receipts (id, workspace_id, company_id, state, kind, currency, total_minor)
  values (pg_temp.u(20), pg_temp.u(100), pg_temp.u(100), 'draft', 'sale', 'EUR', 2400);
insert into public.counter_tenders (id, workspace_id, company_id, receipt_id, part, kind, amount_minor, state, created_datetime)
  values (pg_temp.u(21), pg_temp.u(100), pg_temp.u(100), pg_temp.u(20), 1, 'card', 2400, 'requested', now() - interval '14 minutes');
select is(pg_temp.said(1, 'cardPayments'), '', 'a card payment of 14 minutes raises no line');
update public.counter_tenders set created_datetime = now() - interval '15 minutes' where id = pg_temp.u(21);
select is(pg_temp.said(1, 'cardPayments'), 'requested:2400:1', 'one of 15 minutes does, with its amount');
update public.counter_tenders set state = 'unknown' where id = pg_temp.u(21);
select is(pg_temp.said(1, 'cardPayments'), 'unknown:2400:1', 'and so does one whose answer is unknown');
select is(pg_temp.said(2, 'cardPayments'), 'ERR DKN01', 'a member without the right is not told');
update public.counter_tenders set state = 'accepted' where id = pg_temp.u(21);
select is(pg_temp.said(1, 'cardPayments'), '', 'an answered one is gone');

-- ── the signature of a sale ──
insert into public.counter_tse_transactions (id, workspace_id, company_id, receipt_id, draft_revision, till_id, tx_id, signed_data, state, created_datetime)
  values (pg_temp.u(31), pg_temp.u(100), pg_temp.u(100), pg_temp.u(20), 1, pg_temp.u(33), pg_temp.u(32), '{}', 'requested', now() - interval '14 minutes');
select is(pg_temp.said(1, 'tillSignatures'), '', 'a signature asked for a moment ago raises no line');
update public.counter_tse_transactions set created_datetime = now() - interval '1 day' where id = pg_temp.u(31);
select is(pg_temp.said(1, 'tillSignatures'), 'requested:2400:1', 'one without an answer does');
update public.counter_tse_transactions set state = 'unknown', close_reason = 'session_closed', close_tried_at = now() - interval '1 minute' where id = pg_temp.u(31);
select is(pg_temp.said(1, 'tillSignatures'), '', 'one the sweep has just tried again raises no line');
update public.counter_tse_transactions set close_tried_at = now() - interval '1 hour' where id = pg_temp.u(31);
select is(pg_temp.said(1, 'tillSignatures'), 'left:2400:1', 'so does what the sweep left open');
select is(pg_temp.said(2, 'tillSignatures'), 'ERR DKN01', 'a member without the right is not told');
update public.counter_tse_transactions set state = 'failed', failure_reason = 'cancelled' where id = pg_temp.u(31);
select is(pg_temp.said(1, 'tillSignatures'), '', 'one that ended is gone');

-- ── the e-mails ──
insert into public.invoices (id, workspace_id, company_id, number, total_cents, currency, member_id, issuer_member_id, title, lines, member_name, workspace_name, issuer_name, signature)
  values (pg_temp.u(40), pg_temp.u(100), pg_temp.u(100), 'F-12', 9900, 'EUR', pg_temp.u(12), pg_temp.u(11), 'x', '[]', 'x', 'x', 'x', 'x');
insert into public.invoice_email_sends (id, workspace_id, company_id, invoice_id, actor_member_id, kind, state, recipient, language, created_datetime)
  values (pg_temp.u(41), pg_temp.u(100), pg_temp.u(100), pg_temp.u(40), pg_temp.u(11), 'first', 'unconfirmed', 'c@example.org', 'en', now() - interval '2 hours');
insert into public.reminder_email_sends (id, workspace_id, company_id, invoice_id, intent_id, actor_member_id, level, state, recipient, language, created_datetime)
  values (pg_temp.u(42), pg_temp.u(100), pg_temp.u(100), pg_temp.u(40), pg_temp.u(45), pg_temp.u(11), 1, 'unconfirmed', 'c@example.org', 'en', now() - interval '1 hour');
select is(pg_temp.said(1, 'invoiceMails'), 'invoice:F-12:9900:1,reminder:F-12:9900:1', 'an unconfirmed invoice and an unconfirmed reminder each raise a line');
select unalike(pg_temp.run_as(1, format('select public.stopped_outside_v1(%L, array[%L])::text', pg_temp.u(100), 'invoiceMails')), '%example.org%', 'which holds no address');
select is(pg_temp.said(2, 'invoiceMails'), 'ERR DKN01', 'a member without the right is not told');
update public.invoice_email_sends set state = 'delivered' where id = pg_temp.u(41);
update public.reminder_email_sends set state = 'not_delivered' where id = pg_temp.u(42);
select is(pg_temp.said(1, 'invoiceMails'), '', 'a decided one is gone');
insert into public.purchase_orders (id, workspace_id, company_id, year, number, document_number, state, currency, supplier_id, created_by_member_id)
  values (pg_temp.u(43), pg_temp.u(100), pg_temp.u(100), 2026, 7, 'PO-7', 'draft', 'EUR', pg_temp.u(46), pg_temp.u(11));
insert into public.purchase_order_sends (id, workspace_id, company_id, order_id, actor_member_id, state, recipient)
  values (pg_temp.u(44), pg_temp.u(100), pg_temp.u(100), pg_temp.u(43), pg_temp.u(11), 'unconfirmed', 's@example.org');
select is(pg_temp.said(1, 'orderMails'), 'order:PO-7:1', 'an unconfirmed purchase order raises a line');
select is(pg_temp.said(2, 'orderMails'), 'ERR DKN01', 'a member without the right is not told');
update public.purchase_order_sends set state = 'delivered' where id = pg_temp.u(44);
select is(pg_temp.said(1, 'orderMails'), '', 'a decided one is gone');

-- ── a notice of a class ──
insert into public.sessions (id, workspace_id, company_id, starts_at, ends_at, state, service_id, practitioner_id, occupied, capacity, origin)
  select pg_temp.u(50), pg_temp.u(100), pg_temp.u(100), s.at, s.at + interval '1 hour', 'scheduled', pg_temp.u(53), pg_temp.u(11), tstzrange(s.at, s.at + interval '1 hour'), 5, 'single'
    from (select public.business_now(pg_temp.u(100)) + interval '1 day') s(at);
insert into public.session_notices (id, workspace_id, company_id, kind, session_id, booking_id, member_id, occasion) values (pg_temp.u(51), pg_temp.u(100), pg_temp.u(100), 'session_called_off', pg_temp.u(50), pg_temp.u(54), pg_temp.u(12), '1566');
insert into public.session_notice_deliveries (id, workspace_id, company_id, notice_id, member_id, kind, channel, state, attempts, next_attempt_at)
  values (pg_temp.u(52), pg_temp.u(100), pg_temp.u(100), pg_temp.u(51), pg_temp.u(12), 'session_called_off', 'push', 'retry', 1, now() + interval '2 minutes');
delete from public.push_config;
insert into public.push_config (functions_url, anon_key) values ('https://push.example/functions/v1', 'x');
select is(pg_temp.said(1, 'classNotices'), '', 'a notice that is still tried raises no line');
update public.session_notice_deliveries set state = 'failed', next_attempt_at = null where id = pg_temp.u(52);
select is(pg_temp.said(1, 'classNotices'), 'notice:1', 'one that failed does, with how many people');
select is(pg_temp.said(2, 'classNotices'), 'ERR DKN01', 'a member without the right is not told');
update public.session_notice_deliveries set state = 'unknown' where id = pg_temp.u(52);
select is(pg_temp.said(1, 'classNotices'), 'notice:1', 'so does an unknown one');
update public.sessions set starts_at = b.at, ends_at = b.at + interval '1 hour', occupied = tstzrange(b.at, b.at + interval '1 hour')
  from (select public.business_now(pg_temp.u(100)) - interval '1 minute') b(at) where id = pg_temp.u(50);
select is(pg_temp.said(1, 'classNotices'), '', 'once the class has begun it is gone');

-- ── a transfer to the accounting ──
insert into public.accounting_connections (id, workspace_id, company_id, issuer_site_id, target_id, auth_kind, status) values (pg_temp.u(60), pg_temp.u(100), pg_temp.u(100), pg_temp.u(62), 'xero', 'oauth2', 'connected');
insert into public.accounting_deliveries (id, workspace_id, company_id, connection_id, issuer_site_id, target_id, identity_key, idempotency_key, payload_sha256, period_from, period_to, document_id, document_kind, document_number, event_date, status, attempts, sent_at)
  values (pg_temp.u(61), pg_temp.u(100), pg_temp.u(100), pg_temp.u(60), pg_temp.u(62), 'xero', 'k-1', repeat('a', 64), repeat('b', 64), public.workspace_today(pg_temp.u(100)), public.workspace_today(pg_temp.u(100)), pg_temp.u(40), 'invoice', 'F-12', public.workspace_today(pg_temp.u(100)), 'sent', 1, now());
select is(pg_temp.said(1, 'accountingTransfers'), '', 'a transfer that is still under way raises no line');
update public.accounting_deliveries set status = 'failed', attempts = 3 where id = pg_temp.u(61);
select is(pg_temp.said(1, 'accountingTransfers'), 'transfer:F-12:1', 'one that failed does');
select is(pg_temp.said(2, 'accountingTransfers'), 'ERR DKN01', 'a member without the right is not told');
update public.accounting_connections set status = 'expired' where id = pg_temp.u(60);
select is(pg_temp.said(1, 'accountingTransfers'), '', 'where the connection does not stand, its own line says so');
update public.accounting_connections set status = 'connected' where id = pg_temp.u(60);
update public.accounting_deliveries set status = 'acknowledged', acknowledged_at = now(), remote_id = 'R-1' where id = pg_temp.u(61);
select is(pg_temp.said(1, 'accountingTransfers'), '', 'one that arrived is gone');

-- ── a status message a joined server refused ──
insert into public.enrolled_installations (installation_id, origin, publishable_key, roles, capability_versions, enabled) values (pg_temp.u(70), 'https://partner.example', 'sb_publishable_' || repeat('a', 24), '{workspace_host}', '{workspace@1}', true);
insert into public.identity_status_outbox (event_id, target_installation_id, issuer, subject, revision, status, issued_at, valid_until, body, state, outcome, attempts, last_attempt_at)
  values (pg_temp.u(71), pg_temp.u(70), 'https://issuer.example', 'person-1', 900001, 'erased', now() - interval '1 minute', now() + interval '14 minutes', '{"subject": "person-1"}', 'refused', 'unlinked_subject', 1, now() - interval '1 minute');
create temp table before_again as select md5(o.body::text || o.event_id || o.revision || o.valid_until) as h, (select count(*) from public.identity_status_outbox) as n
  from public.identity_status_outbox o where o.event_id = pg_temp.u(71);
grant select on before_again to authenticated;
select is(pg_temp.run_as(3, $q$select string_agg(concat_ws(' ', x ->> 'server', x ->> 'count', x ->> 'again'), ',') || (public.instance_refused_statuses_v1()::text like '%person-1%')::text from jsonb_array_elements(public.instance_refused_statuses_v1()) x$q$),
  'https://partner.example 1 truefalse', 'the operator is told which server refused, and nothing of the person');
select is(pg_temp.run_as(1, 'select public.instance_refused_statuses_v1()::text') || pg_temp.run_as(1, format('select public.instance_refused_statuses_again_v1(%L)::text', pg_temp.u(70))), 'ERR P0001ERR P0001', 'nobody else is told or sends');
select is(pg_temp.run_as(3, format('select public.instance_refused_statuses_again_v1(%L) ->> ''again''', pg_temp.u(70)))
  || pg_temp.run_as(3, format('select public.instance_refused_statuses_again_v1(%L) ->> ''again''', pg_temp.u(70))), '10', 'sent again once, also when asked twice');
select is((select o.state || (md5(o.body::text || o.event_id || o.revision || o.valid_until) = b.h)::text || ((select count(*) from public.identity_status_outbox) = b.n)::text
  from public.identity_status_outbox o, before_again b where o.event_id = pg_temp.u(71)), 'pendingtruetrue', 'and it is the same message, not a new one');
select is(pg_temp.run_as(3, 'select public.instance_refused_statuses_v1()::text'), '[]', 'while it is on its way the line is gone');
update public.identity_status_outbox set state = 'refused' where event_id = pg_temp.u(71);
alter table public.identity_status_outbox disable trigger user;
update public.identity_status_outbox set valid_until = now() - interval '1 minute', issued_at = now() - interval '16 minutes' where event_id = pg_temp.u(71);
alter table public.identity_status_outbox enable trigger user;
select is(pg_temp.run_as(3, format('select public.instance_refused_statuses_again_v1(%L)::text', pg_temp.u(70))) || (select state from public.identity_status_outbox where event_id = pg_temp.u(71)),
  '{"late": 1, "again": 0}refused', 'one past its time stays refused and is not sent');

-- ── settled with the operator of the other server ──
-- user n settles the message m with a note
create function pg_temp.settle(n int, m int, p_note text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.instance_refused_statuses_settle_v1(array[%L]::uuid[], %L)::text', pg_temp.u(m), p_note));
$$;
-- what the operator reads of the settled ones: server, how many, note, who, and whether a time stands there
create function pg_temp.settled() returns text language sql as $f$
  select pg_temp.run_as(3, $q$select coalesce(string_agg(concat_ws('|', x ->> 'server', x ->> 'count', x ->> 'note', coalesce(x ->> 'who', '-'), (x ->> 'at' is not null)::text), ',' order by x ->> 'note'), '')
    from jsonb_array_elements(public.instance_settled_statuses_v1()) x$q$);
$f$;
select is(pg_temp.settle(3, 71, '') || pg_temp.settle(3, 71, E' \t\n ') || pg_temp.settle(3, 71, null), 'ERR DKN02ERR DKN02ERR DKN02', 'a note is required, blanks are none');
select is(pg_temp.settle(3, 71, repeat('x', 501)), 'ERR DKN02', 'a note has a longest length');
select is(pg_temp.settle(1, 71, 'by telephone') || pg_temp.run_as(1, 'select public.instance_settled_statuses_v1()::text'), 'ERR P0001ERR P0001', 'nobody but the operator settles or reads what was settled');
select is(pg_temp.run_as(3, format('select public.instance_refused_statuses_settle_v1(array[%L]::uuid[], %L)::text', pg_temp.u(71), 'by telephone'), 'aal1'), 'ERR P0001', 'nor the operator without the second factor');
select is((select count(*)::int from public.identity_status_outbox where handled_at is not null or handled_note is not null), 0, 'and none of that recorded anything');
select is(pg_temp.settle(3, 71, '  by telephone  '), '{"settled": 1}', 'the operator settles it');
select is(pg_temp.run_as(3, 'select public.instance_refused_statuses_v1()::text') || ' ' || pg_temp.settled(), '[] https://partner.example|1|by telephone|stopped3|true',
  'the line is gone, and the list says which server, how many, the note, who and when');
select is((select o.state || o.outcome || ((select count(*) from public.identity_status_outbox) = b.n)::text from public.identity_status_outbox o, before_again b
  where o.event_id = pg_temp.u(71)), 'refusedunlinked_subjecttrue', 'the message stays refused, and none is added');
select is(pg_temp.settle(4, 71, 'by letter') || ' ' || pg_temp.settled(), '{"settled": 0} https://partner.example|1|by telephone|stopped3|true', 'a second operator changes nothing, and the first note stays');
alter table public.identity_status_outbox disable trigger user;
update public.identity_status_outbox set valid_until = now() + interval '14 minutes', issued_at = now() - interval '1 minute' where event_id = pg_temp.u(71);
alter table public.identity_status_outbox enable trigger user;
select is(pg_temp.run_as(3, format('select public.instance_refused_statuses_again_v1(%L)::text', pg_temp.u(70))), '{"late": 0, "again": 0}', 'a settled one is not sent again, also within its time');
insert into public.identity_status_outbox (event_id, target_installation_id, issuer, subject, revision, status, issued_at, valid_until, body, state, outcome, attempts, last_attempt_at)
  values (pg_temp.u(72), pg_temp.u(70), 'https://issuer.example', 'person-1', 900002, 'erased', now() - interval '1 minute', now() + interval '14 minutes', '{"subject": "person-1"}', 'refused', 'unlinked_subject', 1, now() - interval '1 minute');
select is(pg_temp.run_as(3, $q$select string_agg(concat_ws(' ', x ->> 'count', x ->> 'messages'), ',') from jsonb_array_elements(public.instance_refused_statuses_v1()) x$q$),
  format('1 ["%s"]', pg_temp.u(72)), 'a newer refused message about the same account is a line of its own');
select ok(pg_temp.run_as(3, 'select public.instance_refused_statuses_v1()::text || public.instance_settled_statuses_v1()::text') !~ '(person-1|issuer|^ERR)', 'no answer names the account');
-- the operator who settled it leaves: what they wrote stays, their name does not
select pg_temp.settle(4, 72, 'by letter');
set local session_replication_role = origin;
delete from auth.users where id = pg_temp.u(4);
select is(pg_temp.settled(), 'https://partner.example|1|by letter|-|true,https://partner.example|1|by telephone|stopped3|true', 'without the name once the account is gone');

select * from finish();
rollback;
