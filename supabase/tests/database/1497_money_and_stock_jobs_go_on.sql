-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The jobs about money and stock go on after a record that cannot be done. In each of three businesses one is due, and the one in the
-- middle cannot be done: the first and the last are, nothing of the middle one stays, and it stands in the record of the jobs with its
-- reason and since when. A second run does nothing twice; once the cause is gone it is done and nothing is stuck. For the reminders, a
-- business whose own rules cannot be read is one failure, and a person who asks for one business still gets the failure itself.
begin;
select plan(22);
-- The notices need an address to be handed over to; this one is nobody's, and the test is rolled back.
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://functions.example.test', 'public-test-key')
  on conflict (id) do update set functions_url = excluded.functions_url, anon_key = excluded.anon_key;

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005622' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a run of a job as the scheduler makes it: its answer, or the code of the error that ended it
create function pg_temp.run(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  execute p_sql into v;
  return v;
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
-- what the latest row of a job says is stuck: the number of the test and the reason, or "nothing"
create function pg_temp.stuck(p_job text) returns text language sql as $f$
  select coalesce((select coalesce((select string_agg(replace(f ->> 'item', '00000000-0000-4000-8000-00005622', '') || ' ' || (f ->> 'reason'),
                                                      ', ' order by f ->> 'item' collate "C")
                                      from jsonb_array_elements(r.failures) f), 'nothing')
                     from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1), 'no row');
$f$;
-- since when the first record of the latest row is stuck
create function pg_temp.since(p_job text) returns text language sql as $f$
  select r.failures -> 0 ->> 'since' from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1;
$f$;
-- the rows of a job, and how often the latest was renewed
create function pg_temp.rows(p_job text) returns text language plpgsql as $f$
begin
  return (select count(*) || ' rows, repeated ' || (array_agg(r.repeats order by r.finished_at desc))[1] from public.maintenance_runs r where r.job = p_job);
end $f$;
-- a record named in t.fault cannot be written: what a rule of the database or a refusal of a function does to it
create function pg_temp.fault() returns trigger language plpgsql as $f$
begin
  if position((to_jsonb(new) #>> string_to_array(tg_argv[0], '.')) in current_setting('t.fault', true)) > 0 then
    raise exception 'this record cannot be written' using errcode = current_setting('t.code');
  end if;
  return new;
end $f$;
do $$ begin perform set_config('t.fault', '', true); perform set_config('t.code', '23514', true); end $$;
-- the records with these numbers cannot be written, with this code; none: every cause is gone
create function pg_temp.broken(p_code text, variadic p_n int[] default '{}') returns void language sql as $f$
  select set_config('t.fault', coalesce((select string_agg(pg_temp.u(n)::text, ',') from unnest(p_n) n), ''), true), set_config('t.code', p_code, true);
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goesonb-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, dunning_rules)
select pg_temp.u(100 + b), 'House ' || b, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
       '{"dunning": true, "paymentReminders": true, "services": true, "stockManagement": true, "stockCounts": true, "stockCycleCounts": true}',
       '{"levels": 3, "first_after_days": 30, "between_days": 14, "automatic": true}'
  from generate_series(1, 3) b;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + 10 * (n - 1) + b), pg_temp.u(100 + b), pg_temp.u(n), n = 1, n = 1, 'active'
  from generate_series(1, 3) b, generate_series(1, 2) n;
-- an invoice in each business that has been overdue for a month, and a second one in the business in the middle
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, issued_at)
select pg_temp.u(300 + i), pg_temp.u(100 + b), pg_temp.u(210 + b), pg_temp.u(200 + b), 'R-' || i, 'T', '[]'::jsonb, 5000, 'EUR', 'A', 'House', 'Owner',
       'sig', now() - interval '60 days' from (values (1, 1), (2, 2), (3, 3), (4, 2)) x(i, b);
do $$
declare t text[];
begin
  foreach t slice 1 in array array[array['reminder_intents', 'invoice_id'], array['reminder_attempts', 'intent_id'], array['invoice_transmissions', 'id'],
                                   array['events', 'payload.transmission'], array['events', 'payload.task'], array['stock_count_tasks', 'plan_id']] loop
    execute format('create trigger %I before insert or update on public.%I for each row execute function pg_temp.fault(%L)', 'zz_fault_' || replace(t[2], '.', '_'), t[1], t[2]);
  end loop;
end $$;
create function pg_temp.reminded() returns text language sql as $f$
  select string_agg(i.number || ':' || (select count(*) from public.invoice_reminders r where r.invoice_id = i.id), ' ' order by i.number)
    from public.invoices i where i.id in (pg_temp.u(301), pg_temp.u(302), pg_temp.u(303), pg_temp.u(304));
$f$;
-- what a person signed in gets for one business
create function pg_temp.asks(p_ws int) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute format('select public.sweep_payment_reminders(%L)::text', '00000000-0000-4000-8000-00005622' || lpad(p_ws::text, 4, '0')) into v;
  exception when others then v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;

-- ── the reminders ──
do $$ begin
  update public.workspaces set dunning_rules = dunning_rules || '{"levels": "three"}' where id = pg_temp.u(102);
end $$;
select is(pg_temp.run('select public.sweep_payment_reminders()') || ' ' || pg_temp.reminded(), '2 R-1:1 R-2:0 R-3:1 R-4:0',
          'a business whose rules cannot be read keeps nobody else from being reminded');
select is(pg_temp.stuck('payment-reminders'), 'business:0102 bad_value', 'it stands in the record once, not once for each invoice');
select is(pg_temp.asks(102) || ' ' || pg_temp.rows('payment-reminders'), 'ERR 22P02 1 rows, repeated 0', 'a person who asks for it gets the failure, and the record does not change');
do $$ begin
  update public.workspaces set dunning_rules = dunning_rules || '{"levels": 3}' where id = pg_temp.u(102);
  perform pg_temp.broken('DKN04', 302);
end $$;
select is(pg_temp.run('select public.sweep_payment_reminders()') || ' ' || pg_temp.reminded(), '1 R-1:1 R-2:0 R-3:1 R-4:1',
          'one invoice that cannot be done keeps no other of its business from being done, and nobody is reminded twice');
select is(pg_temp.stuck('payment-reminders'), 'invoice:0302 refused', 'the invoice stands in the record');
select is((select count(*)::int from public.events e where e.type = 'invoice_reminder' and e.payload ->> 'invoice_id' = pg_temp.u(302)::text), 0, 'and no news of it was written');
do $$ begin perform set_config('t.since', pg_temp.since('payment-reminders'), true); end $$;
select is(pg_temp.run('select public.sweep_payment_reminders()') || ' ' || pg_temp.rows('payment-reminders') || ' ' || (pg_temp.since('payment-reminders') = current_setting('t.since')),
          '0 2 rows, repeated 1 true', 'the next run renews the row and keeps the time since when');
select is(pg_temp.asks(102) || ' ' || pg_temp.rows('payment-reminders'), 'ERR DKN04 2 rows, repeated 1', 'a person who asks for the business gets the refusal');
do $$ begin perform pg_temp.broken('DKN04'); end $$;
select is(pg_temp.run('select public.sweep_payment_reminders()') || ' ' || pg_temp.reminded() || ' ' || pg_temp.stuck('payment-reminders'),
          '1 R-1:1 R-2:1 R-3:1 R-4:1 nothing', 'once the cause is gone it is reminded, and nothing is stuck');

-- ── the answers to the reminders sent ──
do $$ begin
  insert into public.reminder_attempts (id, workspace_id, intent_id, channel, outcome, net_request_id, at)
  select pg_temp.u(400 + b), i.workspace_id, i.id, 'push', 'queued', 562200000 + b, now() - interval '1 minute'
    from generate_series(1, 3) b join public.reminder_intents i on i.invoice_id = pg_temp.u(300 + b);
  insert into net._http_response (id, status_code, content, timed_out, created)
  select 562200000 + b, 200, '{"sent": 1}', false, now() from generate_series(1, 3) b;
  perform set_config('t.fault', (select i.id::text from public.reminder_intents i where i.invoice_id = pg_temp.u(302)), true);
  perform set_config('t.code', '23503', true);
end $$;
select is(pg_temp.run('select public.reconcile_reminder_attempts()') || ' ' || pg_temp.stuck('reminder-reconcile'), '2 reminder_attempt:0402 broken_rule',
          'two of three answers are written down, the one in the middle stands in the record');
select is(pg_temp.run('select public.reconcile_reminder_attempts()'), '0', 'the next run writes none twice');
do $$ begin perform pg_temp.broken('23503'); end $$;
select is(pg_temp.run('select public.reconcile_reminder_attempts()') || ' ' || pg_temp.stuck('reminder-reconcile'), '1 nothing', 'then the third, and nothing is stuck');

-- ── the electronic invoices without an answer ──
insert into public.invoice_transmissions (id, workspace_id, invoice_id, provider, status, phase, deadline, environment, destination)
select pg_temp.u(500 + b), pg_temp.u(100 + b), pg_temp.u(300 + b), 'generic', 'accepted', 'sent', now() - interval '1 minute', 'prod', 'government'
  from generate_series(1, 3) b;
-- sent, and the time for the answer is over
set local session_replication_role = replica;
update public.invoice_transmissions set phase = 'sent', deadline = now() - interval '1 minute' where workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
set local session_replication_role = origin;
create function pg_temp.phases() returns text language sql as $f$
  select string_agg(t.phase || ':' || (select count(*) from public.events e where e.payload ->> 'transmission' = t.id::text), ' ' order by t.id)
    from public.invoice_transmissions t where t.workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
$f$;
create trigger zz_fault_row before update on public.invoice_transmissions for each row when (current_setting('t.part', true) = 'phase') execute function pg_temp.fault('id');
drop trigger zz_fault_id on public.invoice_transmissions;
do $$ begin perform set_config('t.part', 'phase', true); perform pg_temp.broken('23514', 502); end $$;
select is(pg_temp.run('select public.einvoice_sweep()') || ' ' || pg_temp.phases(), '{"told": 2, "expired": 2} uncertain:1 sent:0 uncertain:1',
          'two of three are looked at');
select is(pg_temp.stuck('einvoice-sweep'), 'transmission:0502 broken_rule', 'the one in the middle stands in the record');
do $$ begin perform set_config('t.part', 'notice', true); end $$;
select is(pg_temp.run('select public.einvoice_sweep()') || ' ' || pg_temp.phases() || ' ' || pg_temp.stuck('einvoice-sweep') || ' ' || pg_temp.rows('einvoice-sweep'),
          '{"told": 0, "expired": 1} uncertain:1 uncertain:0 uncertain:1 transmission:0502 broken_rule 1 rows, repeated 1',
          'when only its notice cannot be written, what is done stays done');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is(pg_temp.run('select public.einvoice_sweep()') || ' ' || pg_temp.phases() || ' ' || pg_temp.stuck('einvoice-sweep'),
          '{"told": 1, "expired": 0} uncertain:1 uncertain:1 uncertain:1 nothing', 'then its owner is told, once, and nothing is stuck');

-- ── the stock that is counted in turn ──
do $$ begin
  insert into public.stock_count_plans (id, workspace_id, name, scope_kind, interval_days, next_due_on)
  select pg_temp.u(600 + b), pg_temp.u(100 + b), 'Weekly', 'high_value', 7, public.workspace_today(pg_temp.u(100 + b)) from generate_series(1, 3) b;
  perform pg_temp.broken('23514', 602);
end $$;
select is(pg_temp.run('select public.stock_cycle_counts_due()') || ' ' || pg_temp.stuck('stock-cycle-counts'), '2 count_plan:0602 broken_rule',
          'the plans of two businesses are due, the one in the middle stands in the record');
select is(pg_temp.run('select public.stock_cycle_counts_due()') || ' ' || pg_temp.rows('stock-cycle-counts'), '0 1 rows, repeated 1', 'the next run makes none twice');
select is(pg_temp.run(format('select public.stock_cycle_counts_due(%L)', pg_temp.u(102))) || ' ' || pg_temp.rows('stock-cycle-counts'), '0 1 rows, repeated 1',
          'a run of one business does not touch the record of the run of all');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is(pg_temp.run('select public.stock_cycle_counts_due()') || ' ' || pg_temp.stuck('stock-cycle-counts'), '1 nothing', 'then the third, and nothing is stuck');
do $$ begin
  insert into public.stock_count_tasks (id, workspace_id, plan_id, due_on, state)
  select pg_temp.u(610 + b), pg_temp.u(100 + b), pg_temp.u(600 + b), public.workspace_today(pg_temp.u(100 + b)) - 90, 'open' from generate_series(1, 3) b;
  perform pg_temp.broken('23514', 612);
end $$;
create function pg_temp.late() returns int language sql as $f$ select count(*)::int from public.events e where e.type = 'stock_count_overdue' and e.workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103)) $f$;
select is(pg_temp.run('select public.stock_cycle_counts_due()') || ' ' || pg_temp.late() || ' ' || pg_temp.stuck('stock-cycle-counts'), '0 2 business:0102 broken_rule',
          'of three late counts two are told, the business in the middle stands in the record');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is(pg_temp.run('select public.stock_cycle_counts_due()') || ' ' || pg_temp.late() || ' ' || pg_temp.stuck('stock-cycle-counts'), '0 3 nothing', 'then the third is told');

select * from finish();
rollback;
