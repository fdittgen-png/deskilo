-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A press whose answer was lost is pressed again: a part of a credit note paid back, an agreement for a repeated expense and
-- more half days each act once for one request id, and twice for two. The same id with other content, or of another person, is
-- refused; whoever may not is refused whatever id they send; an app that sends no id goes on as before, and where a request
-- like it still waits, it is told so. What is compared is not the answer alone: after a repeat no table of the business has
-- another row, so no posting, entitlement, request or notice came with it. Two sessions at once: scripts/money_twice_race.sh.
-- Rolled back.
begin;
select plan(52);
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00005847' || lpad(n::text, 4, '0'))::uuid; $$;
-- p_sql as user n: its answer as text, or 'ERR <sqlstate>' and the detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- how many rows of the business each table holds: what any act leaves behind, a notice as well as a posting
create function pg_temp.rows() returns jsonb language plpgsql as $f$
declare t text; n bigint; v jsonb := '{}';
begin
  for t in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' order by 1 loop
    execute format('select count(*) from public.%I where workspace_id = $1', t) into n using pg_temp.u(100);
    if n > 0 then v := v || jsonb_build_object(t, n); end if;
  end loop;
  return v;
end $f$;
-- the tables of [p_after] that hold another number of rows than in [p_before], with the difference
create function pg_temp.added(p_before jsonb, p_after jsonb) returns text language sql immutable as $f$
  select coalesce(string_agg(k || ' ' || to_char(coalesce((p_after ->> k)::int, 0) - coalesce((p_before ->> k)::int, 0), 'SGFM990'), ', ' order by k collate "C"), 'nothing')
    from (select jsonb_object_keys(p_before || p_after) as k) t where p_after ->> k is distinct from p_before ->> k
$f$;
-- one command as user n, kept with what it added under [p_key]
create function pg_temp.act(p_key text, n int, p_call text) returns void language plpgsql as $f$
declare b jsonb := pg_temp.rows();
begin
  perform set_config('t.' || p_key, pg_temp.run_as(n, 'select (' || p_call || ')::text'), true);
  perform set_config('t.' || p_key || '_added', pg_temp.added(b, pg_temp.rows()), true);
end $f$;
create function pg_temp.got(p_key text) returns text language sql stable as $f$ select current_setting('t.' || p_key) $f$;
create function pg_temp.added_by(p_key text) returns text language sql stable as $f$ select current_setting('t.' || p_key || '_added') $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'money' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
values (pg_temp.u(100), 'Money twice', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
 '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "placeBooking": true, "expenses": true, "scheduledExpenses": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at, overage_policy) values
 (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, '2026-01-01', 'package'), (pg_temp.u(203), pg_temp.u(100), pg_temp.u(3), true, true, '2026-01-01', 'package');
insert into public.members (id, workspace_id, user_id, subscription_pct, joined_at, customer_capacity) values
 (pg_temp.u(202), pg_temp.u(100), pg_temp.u(2), 50, '2026-01-01', 'consumer'), (pg_temp.u(204), pg_temp.u(100), pg_temp.u(4), 50, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
delete from public.validation_policies where workspace_id = pg_temp.u(100);
create function pg_temp.inv(p_n int, p_cents int, p_credits int default null) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on, issued_at, credit_of_invoice_id)
  select pg_temp.u(p_n), w.id, pg_temp.u(202), pg_temp.u(201), 'N-' || p_n, 'Course', '[]'::jsonb, p_cents, 'EUR', 'Payer', 'Money twice', 'Owner', 'sig', null, 'full', 'standalone',
   public.workspace_today(w.id) - 60, public.workspace_today(w.id) - 40, now() - interval '60 days', case when p_credits is not null then pg_temp.u(p_credits) end from public.workspaces w where w.id = pg_temp.u(100)
$f$;
-- three paid invoices of 200.00, each with a credit note of 100.00
do $d$ declare n int; v text; begin
 foreach n in array array[401, 402, 403] loop
  perform pg_temp.inv(n, 20000);
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
   select pg_temp.u(n + 100), w.id, pg_temp.u(202), 'credit', 'payment', 20000, 'Transfer', to_char(public.workspace_today(w.id), 'YYYY-MM'), public.workspace_today(w.id) from public.workspaces w where w.id = pg_temp.u(100);
  v := pg_temp.run_as(1, format('select public.match_invoice(%L, %L, ''exact'')::text', pg_temp.u(n), pg_temp.u(n + 100)));
  if v like 'ERR%' then raise exception 'the invoice % is not paid: %', n, v; end if;
  perform pg_temp.inv(n + 10, -10000, n);
 end loop; end $d$;
-- what was paid back on credit note n: the parts, the sum its match holds, and the postings of the customer's account
create function pg_temp.back(n int) returns text language sql as $f$
  select coalesce((select string_agg(r.amount_cents::text, '+' order by r.created_datetime, r.amount_cents) from public.credit_note_refunds r where r.invoice_id = pg_temp.u(n)), 'none')
    || ' = ' || coalesce((select m.paid_cents::text from public.invoice_matches m where m.invoice_id = pg_temp.u(n)), 'no match')
    || ', posted ' || (select count(*) || ' of ' || coalesce(sum(l.amount_cents), 0) from public.ledger_entries l
                        where l.category = 'refund' and l.description like 'Refund N-' || n || '%')
$f$;

-- ── a part of a credit note paid back ──
create function pg_temp.refund(p_note int, p_req int, p_cents int default 3000, p_text text default 'back') returns text language sql immutable as $f$
  select format('public.request_refund(%L, %L, %L, null, ''transfer'', p_request_id => %L)', pg_temp.u(p_note), p_text, p_cents, pg_temp.u(p_req)) $f$;
do $d$ begin
 perform pg_temp.act('r1', 1, pg_temp.refund(411, 901)); perform pg_temp.act('r2', 1, pg_temp.refund(411, 901));
end $d$;
select is(pg_temp.back(411), '3000 = 3000, posted 1 of 3000', 'paying back 30.00 of a credit note of 100.00 twice under one request id pays back 30.00');
select is(pg_temp.got('r1'), '{"pending": false}', 'the first press is applied');
select is(pg_temp.got('r2')::jsonb - 'replayed', pg_temp.got('r1')::jsonb, 'the second one gets the same answer');
select isnt(pg_temp.added_by('r1'), 'nothing', 'the first left rows');
select is(pg_temp.added_by('r2'), 'nothing', 'the second left none: no posting, no request, no notice');
do $d$ begin
 perform pg_temp.act('r3', 1, format('public.request_refund_v1(%L, %L, ''back'', 3000, null, ''transfer'')', pg_temp.u(411), pg_temp.u(901)));
 perform pg_temp.act('r4', 1, pg_temp.refund(411, 902));
end $d$;
select is(pg_temp.added_by('r3'), 'nothing', 'the id is one request by whichever of the two functions it is sent');
select is(pg_temp.back(411), '3000+3000 = 6000, posted 2 of 6000', 'the same amount on purpose is another request with its own id, and is paid back too');
do $d$ begin
 perform pg_temp.act('r5', 1, pg_temp.refund(411, 901, 1000)); perform pg_temp.act('r6', 1, pg_temp.refund(411, 901, 3000, 'another note'));
 perform pg_temp.act('r7', 1, pg_temp.refund(412, 901));
end $d$;
select is(array[pg_temp.got('r5'), pg_temp.got('r6'), pg_temp.got('r7')], array['ERR DKG30', 'ERR DKG30', 'ERR DKG30'], 'the same id with another amount, note or document is refused');
select is(array[pg_temp.added_by('r5'), pg_temp.added_by('r6'), pg_temp.added_by('r7')], array['nothing', 'nothing', 'nothing'], 'and pays nothing');
do $d$ begin
 perform pg_temp.act('r8', 2, pg_temp.refund(411, 901)); perform pg_temp.act('r9', 5, pg_temp.refund(411, 901)); perform pg_temp.act('r10', 2, pg_temp.refund(411, 999));
end $d$;
select is(array[pg_temp.got('r8'), pg_temp.got('r9'), pg_temp.got('r10')], array['ERR DKN01', 'ERR DKK28', 'ERR DKN01'], 'whoever may not pay back is refused, with an id that is known and with a new one');
-- an app that sends no id: two parts of the same amount, as before
do $d$ begin
 perform pg_temp.act('r11', 1, format('public.request_refund(%L, ''back'', 3000, null, ''transfer'')', pg_temp.u(412)));
 perform pg_temp.act('r12', 1, format('public.request_refund(%L, ''back'', 3000, null, ''transfer'')', pg_temp.u(412)));
end $d$;
select is(pg_temp.back(412), '3000+3000 = 6000, posted 2 of 6000', 'without an id a part is paid back each time it is sent, while something is due');

-- the same at once, by settle_credit_invoice
create function pg_temp.settle(p_note int, p_req int, p_cents int default 3000) returns text language sql immutable as $f$
  select format('public.settle_credit_invoice(%L, ''back'', %L, null, ''transfer'', p_request_id => %L)', pg_temp.u(p_note), p_cents, pg_temp.u(p_req)) $f$;
do $d$ begin perform pg_temp.act('s1', 1, pg_temp.settle(413, 911)); perform pg_temp.act('s2', 1, pg_temp.settle(413, 911)); end $d$;
select is(pg_temp.back(413), '3000 = 3000, posted 1 of 3000', 'settle_credit_invoice: twice under one id pays back once');
select is(array[pg_temp.got('s1'), pg_temp.got('s2'), pg_temp.added_by('s2')], array['', '', 'nothing'], 'it answers nothing both times, and the second left no row');
do $d$ begin
 perform pg_temp.act('s3', 1, pg_temp.settle(413, 912)); perform pg_temp.act('s4', 1, pg_temp.settle(413, 911, 1000)); perform pg_temp.act('s5', 3, pg_temp.settle(413, 911));
 perform pg_temp.act('s6', 2, pg_temp.settle(413, 911)); perform pg_temp.act('s7', 5, pg_temp.settle(413, 999));
end $d$;
select is(pg_temp.back(413), '3000+3000 = 6000, posted 2 of 6000', 'two ids pay back twice');
select is(array[pg_temp.got('s4'), pg_temp.got('s5')], array['ERR DKG30', 'ERR DKG30'], 'the same id with another amount, or of another person, is refused');
select is(array[pg_temp.got('s6'), pg_temp.got('s7')], array['ERR P0001', 'ERR P0001'], 'whoever may not is refused before the id is looked up');
do $d$ begin perform pg_temp.act('s8', 1, format('public.settle_credit_invoice(%L, ''back'', 1000)', pg_temp.u(413))); perform pg_temp.act('s9', 1, format('public.settle_credit_invoice(%L, ''back'', 1000)', pg_temp.u(413))); end $d$;
select is(pg_temp.back(413), '1000+1000+3000+3000 = 8000, posted 4 of 8000', 'without an id as before');

-- where the rule asks for a second person, one request waits for one id
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.u(100), 'refund');
do $d$ begin perform pg_temp.act('w1', 1, pg_temp.refund(413, 921, 1000)); perform pg_temp.act('w2', 1, pg_temp.refund(413, 921, 1000)); perform pg_temp.act('w3', 1, pg_temp.refund(413, 922, 1000)); end $d$;
select is(pg_temp.got('w2')::jsonb - 'replayed', pg_temp.got('w1')::jsonb, 'a payout that waits for a second person: the repeat names the same request');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(100) and type = 'refund' and status = 'pending'), 1, 'one request waits');
select is(pg_temp.added_by('w2'), 'nothing', 'and the second person is told once');
select is(pg_temp.got('w3'), 'ERR DKI06', 'while it waits another payout is refused, under its own id too');
delete from public.validation_policies where workspace_id = pg_temp.u(100);

-- ── an agreement for a repeated expense ──
create function pg_temp.agree(p_req int, p_cents int default 5000, p_title text default 'Parking') returns text language sql immutable as $f$
  select format('public.create_expense_schedule(%L, %L, %L, ''2026-12-01'', ''month'', p_description => ''Place 4''%s)', pg_temp.u(100), p_title, p_cents,
                case when p_req is not null then format(', p_request_id => %L', pg_temp.u(p_req)) else '' end) $f$;
create function pg_temp.agreements() returns text language sql as $f$
  select (select count(*) from public.expense_schedules s where s.workspace_id = pg_temp.u(100)) || ' agreements, '
      || (select count(*) from public.events e where e.workspace_id = pg_temp.u(100) and e.type = 'expense_schedule') || ' requests' $f$;
do $d$ begin perform pg_temp.act('a1', 2, pg_temp.agree(931)); perform pg_temp.act('a2', 2, pg_temp.agree(931)); end $d$;
select is(pg_temp.agreements(), '1 agreements, 1 requests', 'an agreement sent twice under one id is one agreement');
select matches(pg_temp.got('a1'), '^[0-9a-f-]{36}$', 'the first press names it');
select is(pg_temp.got('a2'), pg_temp.got('a1'), 'the second names the same one');
select is(pg_temp.added_by('a2'), 'nothing', 'and leaves no row');
do $d$ begin
 perform pg_temp.act('a3', 2, pg_temp.agree(931, 5100)); perform pg_temp.act('a4', 4, pg_temp.agree(931)); perform pg_temp.act('a5', 5, pg_temp.agree(931)); perform pg_temp.act('a6', 5, pg_temp.agree(999));
end $d$;
select is(array[pg_temp.got('a3'), pg_temp.got('a4')], array['ERR DKG30', 'ERR DKG30'], 'the same id with another amount, or of another person, is refused');
select is(array[pg_temp.got('a5'), pg_temp.got('a6')], array['ERR DKN01', 'ERR DKN01'], 'whoever is no member is refused before the id is looked up');
-- what is refused names its field, and its id is free for the corrected entries
do $d$ begin perform pg_temp.act('a13', 2, pg_temp.agree(934, 0)); perform pg_temp.act('a14', 2, pg_temp.agree(934, 5000, ' ')); end $d$;
select is(array[pg_temp.got('a13'), pg_temp.got('a14')],
  array['ERR DKG11 {"field": "amount_cents", "reason": "out_of_range"}', 'ERR DKG11 {"field": "title", "reason": "out_of_range"}'], 'a refused entry is named');
select is(array[pg_temp.added_by('a13'), pg_temp.added_by('a14')], array['nothing', 'nothing'], 'and nothing is kept of it');
-- without an id the agreement that waits tells the repeat
do $d$ begin perform pg_temp.act('a7', 2, pg_temp.agree(null)); perform pg_temp.act('a8', 2, pg_temp.agree(null, 5100)); perform pg_temp.act('a9', 4, pg_temp.agree(null)); end $d$;
select is(pg_temp.got('a7'), format('ERR DK409 {"reason": "already_waiting", "schedule_id": "%s"}', pg_temp.got('a1')), 'without an id the same agreement is refused while it waits, and the refusal names it');
select is(array[left(pg_temp.got('a8'), 3) <> 'ERR', left(pg_temp.got('a9'), 3) <> 'ERR'], array[true, true], 'another amount, or another person, is another agreement');
select is(pg_temp.agreements(), '3 agreements, 3 requests', 'three stand');
do $d$ begin perform pg_temp.act('a10', 2, pg_temp.agree(932)); end $d$;
select is(pg_temp.agreements(), '4 agreements, 4 requests', 'the same agreement on purpose, under its own id, is a second one');
-- both decided: one amount falls due each month for one id
do $d$ declare v text; e uuid; begin
 for e in select ev.id from public.events ev where ev.workspace_id = pg_temp.u(100) and ev.type = 'expense_schedule' and ev.payload ->> 'schedule_id' = pg_temp.got('a1') loop
  v := pg_temp.run_as(1, format('select public.respond_to_event(%L, true)::text', e));
  if v like 'ERR%' then raise exception 'the agreement is not approved: %', v; end if;
 end loop; end $d$;
select is((select string_agg(status, ', ') from public.expense_schedules where id = pg_temp.got('a1')::uuid), 'active', 'approved, it runs');
do $d$ begin perform pg_temp.act('a11', 2, pg_temp.agree(931)); perform pg_temp.act('a12', 2, pg_temp.agree(933)); end $d$;
select is(array[pg_temp.got('a11'), pg_temp.added_by('a11')], array[pg_temp.got('a1'), 'nothing'], 'the lost answer asked for after the decision is still the first one');
-- declined before the answer was asked for again: whoever asked reads that, and only a new id is a new agreement
do $d$ declare v text := pg_temp.run_as(1, format('select public.respond_to_event(%L, false)::text',
  (select ev.id from public.events ev where ev.type = 'expense_schedule' and ev.payload ->> 'schedule_id' = pg_temp.got('a10')))); begin
 if v like 'ERR%' then raise exception 'the agreement is not declined: %', v; end if;
 perform pg_temp.act('a15', 2, pg_temp.agree(932)); end $d$;
select is(array[pg_temp.got('a15'), pg_temp.added_by('a15'), pg_temp.run_as(2, format('select status from public.expense_schedules where id = %L', pg_temp.got('a10')))],
  array[pg_temp.got('a10'), 'nothing', 'rejected'], 'a declined agreement is named again under its id, adds nothing, and reads as declined to who asked');

-- ── more half days ──
create function pg_temp.more(p_req int, p_half int default 4) returns text language sql immutable as $f$
  select format('public.request_quota_extension(%L, ''2026-12'', %s%s)', pg_temp.u(100), p_half, case when p_req is not null then format(', p_request_id => %L', pg_temp.u(p_req)) else '' end) $f$;
create function pg_temp.asked() returns int language sql as $f$ select count(*)::int from public.events where workspace_id = pg_temp.u(100) and type = 'quota' $f$;
do $d$ begin perform pg_temp.act('q1', 2, pg_temp.more(941)); perform pg_temp.act('q2', 2, pg_temp.more(941)); end $d$;
select is(pg_temp.asked(), 1, 'more half days asked twice under one id is one request');
select is(array[pg_temp.got('q2'), pg_temp.added_by('q2')], array[pg_temp.got('q1'), 'nothing'], 'the second press gets the first request, and leaves no row');
do $d$ begin
 perform pg_temp.act('q3', 2, pg_temp.more(941, 5)); perform pg_temp.act('q4', 4, pg_temp.more(941)); perform pg_temp.act('q5', 5, pg_temp.more(941)); perform pg_temp.act('q6', 5, pg_temp.more(999));
end $d$;
select is(array[pg_temp.got('q3'), pg_temp.got('q4')], array['ERR DKG30', 'ERR DKG30'], 'the same id with another number, or of another person, is refused');
select is(array[pg_temp.got('q5'), pg_temp.got('q6')], array['ERR DKN01', 'ERR DKN01'], 'whoever is no member is refused before the id is looked up');
do $d$ begin perform pg_temp.act('q7', 2, pg_temp.more(null)); perform pg_temp.act('q8', 2, pg_temp.more(null, 2)); perform pg_temp.act('q9', 4, pg_temp.more(null)); end $d$;
select is(pg_temp.got('q7'), format('ERR DK409 {"reason": "already_waiting", "event_id": "%s"}', pg_temp.got('q1')), 'without an id the same request is refused while it waits, and the refusal names it');
select is(pg_temp.asked(), 3, 'another number, or another person, is another request');
do $d$ declare v text := pg_temp.run_as(1, format('select public.respond_to_event(%L, true)::text', pg_temp.got('q1'))); begin
 if v like 'ERR%' then raise exception 'the request is not approved: %', v; end if;
 perform pg_temp.act('q10', 2, pg_temp.more(941)); end $d$;
select is((select string_agg(half_days::text, ', ') from public.quota_extensions where workspace_id = pg_temp.u(100) and member_id = pg_temp.u(202)), '4', 'approved, it gives 4 half days, once');
select is(array[pg_temp.got('q10'), pg_temp.added_by('q10')], array[pg_temp.got('q1'), 'nothing'], 'the lost answer asked for after the decision gives no more');
do $d$ begin perform pg_temp.act('q11', 2, pg_temp.more(null)); perform pg_temp.act('q12', 2, pg_temp.more(942)); end $d$;
select is(pg_temp.asked(), 5, 'once decided, as many again can be asked for, without an id and with a new one');
do $d$ declare v text := pg_temp.run_as(1, format('select public.respond_to_event(%L, false)::text', pg_temp.got('q12'))); begin
 if v like 'ERR%' then raise exception 'the request is not declined: %', v; end if;
 perform pg_temp.act('q13', 2, pg_temp.more(942)); end $d$;
select is(array[pg_temp.got('q13'), pg_temp.added_by('q13'), pg_temp.run_as(2, format('select status from public.events where id = %L', pg_temp.got('q12')))],
  array[pg_temp.got('q12'), 'nothing', 'rejected'], 'a declined request is named again under its id, adds nothing, and reads as declined to who asked');

-- ── a repeated expense that came due, confirmed ──
insert into public.expense_occurrences (id, workspace_id, schedule_id, member_id, due_on, amount_cents, status)
values (pg_temp.u(601), pg_temp.u(100), pg_temp.got('a1')::uuid, pg_temp.u(202), '2026-12-01', 5000, 'awaiting_member');
do $d$ begin
 perform pg_temp.act('c1', 2, format('public.confirm_expense_occurrence(%L, 5000)', pg_temp.u(601))); perform pg_temp.act('c2', 2, format('public.confirm_expense_occurrence(%L, 5000)', pg_temp.u(601)));
end $d$;
select is((select count(*) || ' of ' || sum(amount_cents) from public.ledger_entries where workspace_id = pg_temp.u(100) and category = 'expense'), '1 of 5000', 'an expense that came due is credited once');
select is(array[pg_temp.got('c2'), pg_temp.added_by('c2')], array['ERR DKD01', 'nothing'], 'the second confirmation is told that it is decided');

-- ── who keeps the ids ──
select is((select string_agg(command || ' ' || n, ', ' order by command) from (select command, count(*) as n from public.command_request where workspace_id = pg_temp.u(100) group by command) t),
  'create_expense_schedule 3, request_quota_extension 2, settle_credit_invoice 2', 'each id that acted is kept once; a refused one is not');
select is((select count(*)::int from public.command_request where workspace_id = pg_temp.u(100) and outcome is null), 0, 'and each has its answer');
-- the functions of before are gone, so that no call finds two
select is((select string_agg(p.proname || ' ' || p.pronargs, ', ' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('request_refund', 'settle_credit_invoice', 'create_expense_schedule', 'request_quota_extension')),
  'create_expense_schedule 10, request_quota_extension 4, request_refund 6, settle_credit_invoice 6', 'each function stands once');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('request_refund', 'settle_credit_invoice', 'create_expense_schedule', 'request_quota_extension', 'confirm_expense_occurrence')
            and has_function_privilege('anon', p.oid, 'execute')), 0, 'and nobody who is not signed in may call it');
select * from finish();
rollback;
