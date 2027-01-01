-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1543: one month in three test businesses, by the calls the page itself makes: the first goes from the first of January to the last in one
-- change, the second in thirty, the third in one that stops on the way while its drawer is open and is tried again. In the end every table
-- of the three is compared. That such a month is the one of a business in real time is compared in 1530 and 1539. The last part takes a
-- business to days before it was created. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15430000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || ' ' || left(sqlerrm, 90) || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'month-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, role_permissions, booking_rules, feature_flags)
select pg_temp.u(100 + n), 'Same', 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR40303265045', '30326504500014', now(),
  '{"subscription_advance_days": 0, "usage_auto": false}', '{"member": ["makeReservations"]}', '{"granularity": "minutes_30", "open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}',
  '{"systemDate": true, "dunning": true, "paymentReminders": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "standaloneInvoicing": true, "expenses": true, "scheduledExpenses": true, "services": true, "sessions": true, "sessionPasses": true, "sessionNotices": true, "autoCheckInOut": true, "accountingBook": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true, "workspaceOverview": true, "workspaceStatus": true, "capacityKpi": true}'
  from generate_series(1, 3) n;
update public.workspaces set vat_regime_confirmed_at = now(), dunning_rules = coalesce(dunning_rules, '{}') || '{"automatic": true, "levels": 3, "between_days": 14}' where id in (select pg_temp.u(100 + n) from generate_series(1, 3) n);
delete from public.validation_policies where workspace_id in (select pg_temp.u(100 + n) from generate_series(1, 3) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) select pg_temp.u(600 + w), pg_temp.u(100 + w), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 3) w on conflict do nothing;
delete from public.fee_bands where workspace_id in (select pg_temp.u(100 + n) from generate_series(1, 3) n);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) select pg_temp.u(100 + w), 0, 100, 4000, 1000 from generate_series(1, 3) w;
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER' where id in (select pg_temp.u(n) from generate_series(1, 4) n);
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) select pg_temp.u(500 + w), pg_temp.u(100 + w), 'Synthetic site', 'REG-FR', 'FR', true from generate_series(1, 3) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n = 1, 'active', case when n = 2 then 100 else 0 end, 'blocked', '2020-01-01', case when n = 2 then 'business' end from generate_series(1, 3) w, generate_series(1, 4) n;
insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days) select pg_temp.u(100 + w), '2030-12-01', '2031-01-01', 0 from generate_series(1, 3) w
  on conflict (workspace_id) do update set looked_through = excluded.looked_through, started_on = excluded.started_on;
-- the rent of a month, and a small one every week; a term that ends
insert into public.expense_schedules (workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
select pg_temp.u(100 + w), pg_temp.u(201 + 10 * w), x.title, '', x.amount, x.unit, 1, x.day, x.day, x.day, 'active' from generate_series(1, 3) w, (values ('Synthetic rent', 5000, 'month', date '2031-01-15'), ('Synthetic cleaning', 700, 'week', '2031-01-06')) x(title, amount, unit, day);
insert into public.member_term_changes (workspace_id, member_id, kind, from_status, to_status, due_on, state, source) select pg_temp.u(100 + w), pg_temp.u(204 + 10 * w), 'status', 'active', 'paused', '2031-01-20', 'scheduled', 'scheduled' from generate_series(1, 3) w;
insert into public.levels (id, workspace_id, name, sort_order) select pg_temp.u(700 + w), pg_temp.u(100 + w), 'Ground', 0 from generate_series(1, 3) w;
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) select pg_temp.u(710 + w), pg_temp.u(100 + w), pg_temp.u(700 + w), 'Room', 0, 0, 100, 100 from generate_series(1, 3) w;
insert into public.desks (id, workspace_id, office_id, x, y, w, h) select pg_temp.u(720 + w), pg_temp.u(100 + w), pg_temp.u(710 + w), 0, 0, 50, 50 from generate_series(1, 3) w;
insert into public.seats (id, workspace_id, desk_id, x, y) select pg_temp.u(730 + w), pg_temp.u(100 + w), pg_temp.u(720 + w), 0, 0 from generate_series(1, 3) w;
-- a class of every week from the timetable, and one of the tenth that people book
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) select pg_temp.u(301 + 10 * w), pg_temp.u(100 + w), 'Yoga', 0, pg_temp.u(600 + w), 60, 'class', 8, 'on_site' from generate_series(1, 3) w;
insert into public.session_rooms (id, workspace_id, name, kind, capacity) select pg_temp.u(401 + 10 * w), pg_temp.u(100 + w), 'Studio', 'yoga', 12 from generate_series(1, 3) w;
insert into public.session_practitioners (id, workspace_id, display_name) select pg_temp.u(801 + 10 * w), pg_temp.u(100 + w), 'Teacher' from generate_series(1, 3) w;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) select pg_temp.u(100 + w), pg_temp.u(801 + 10 * w), pg_temp.u(301 + 10 * w) from generate_series(1, 3) w;
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local, duration_minutes, capacity, valid_from)
select pg_temp.u(970 + w), pg_temp.u(100 + w), pg_temp.u(301 + 10 * w), pg_temp.u(801 + 10 * w), pg_temp.u(401 + 10 * w), 3, '08:00', 60, 8, '2031-01-01' from generate_series(1, 3) w;
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(901 + 10 * w), pg_temp.u(100 + w), pg_temp.u(301 + 10 * w), pg_temp.u(801 + 10 * w), pg_temp.u(401 + 10 * w), '2031-01-10 18:00+01', '2031-01-10 19:00+01', 1, 'single', 'scheduled' from generate_series(1, 3) w;
insert into public.setting_values (scope, workspace_id, key, value, valid_from) select 'workspace', pg_temp.u(100 + w), 'counter.fiscal_obligation', '"none"', '2030-12-01' from generate_series(1, 3) w;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) select pg_temp.u(100 + w), '2031-01-01 10:00+01', '2031-01-01 10:00+01', pg_temp.u(1) from generate_series(1, 3) w;
select set_config('request.jwt.claims', '', true), set_config('deskilo.clock', '', true);

-- ── the calls of the page ──
create temp table answers (w int, step int generated always as identity, what text, answer text);
create function pg_temp.does(w int, p_user int, p_what text, p_sql text) returns void language sql as $f$
  insert into answers (w, what, answer) select w, p_what, case when v like 'ERR%' then v else 'done' end from pg_temp.as_(p_user, p_sql) v $f$;
create temp table took (w int, days int, ms numeric);
-- chooses the date and runs the days until none is left or one stops; answers what stopped it
create function pg_temp.runs(w int, p_local timestamp) returns text language plpgsql as $f$
declare v text; t timestamptz := clock_timestamp(); n int := 0;
begin
  if p_local is not null then
    v := pg_temp.as_(1, format('select public.set_workspace_clock_v1(%L, %L, (public.workspace_clock_v1(%1$L) ->> ''revision'')::bigint)::text', pg_temp.u(100 + w), p_local));
    if v like 'ERR%' then return v; end if;
  end if;
  loop
    v := pg_temp.as_(1, format('select public.workspace_day_run_v1(%L)::text', pg_temp.u(100 + w)));
    if v like 'ERR%' then return v; end if;
    n := n + 1;
    if v::jsonb ->> 'stopped' is not null or (v::jsonb ->> 'days_left')::int = 0 then exit; end if;
  end loop;
  insert into took values (w, n, extract(epoch from clock_timestamp() - t) * 1000);
  return coalesce((v::jsonb -> 'stopped' ->> 'day') || ' ' || (v::jsonb -> 'stopped' ->> 'job'), 'through');
end $f$;
-- a sale of 12.00 in cash with the [p_ref] of its receipt
create function pg_temp.sells(w int, p_ref text) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w); v uuid;
begin
  perform pg_temp.does(w, 1, 'receipt ' || p_ref, format('select public.counter_receipt_draft_v1(%L, gen_random_uuid(), null, null, %L::jsonb)::text', b, jsonb_build_object('source_ref', p_ref, 'till_id', (select id from public.counter_tills where workspace_id = b),
    'lines', '[{"description": "Synthetic cut", "quantity": "1", "unit_price": "12.00", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]'::jsonb)));
  v := (select id from public.counter_receipts where workspace_id = b and number is null);
  perform pg_temp.does(w, 1, 'payment ' || p_ref, format('select public.counter_receipt_finalize_v1(%L, gen_random_uuid(), %L, 1, ''[{"kind": "cash", "amount_minor": 1200}]'')::text', b, v));
end $f$;
create function pg_temp.first_day(w int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w);
begin
  perform pg_temp.does(w, 1, 'an invoice of December', format('select public.create_invoice(%L, %L, ''2030-12'', null, false, ''subscription'', false)', b, pg_temp.u(202 + 10 * w)));
  update public.invoice_maturities set basis = 'document_term', due_on = '2031-01-05', terms_days = 0, evidence = 'synthetic' where workspace_id = b;
  perform pg_temp.does(w, 2, 'a seat on the eighth', format('select public.create_reservation(%L, %L, null, %L, %L)::text', b, pg_temp.u(730 + w), timestamptz '2031-01-08 09:00+01', timestamptz '2031-01-08 12:00+01'));
  perform pg_temp.does(w, 2, 'a seat on the last day', format('select public.create_reservation(%L, %L, null, %L, %L)::text', b, pg_temp.u(730 + w), timestamptz '2031-01-31 14:00+01', timestamptz '2031-01-31 16:00+01'));
  perform pg_temp.does(w, n, 'person ' || n || ' books the class', format('select public.book_session_once(%L, gen_random_uuid(), %L, %L)::text', b, pg_temp.u(901 + 10 * w), pg_temp.u(200 + 10 * w + n))) from generate_series(2, 3) n;
  perform pg_temp.does(w, 1, 'a till', format('select public.counter_till_save_v1(%L, gen_random_uuid(), null, ''Till'', null, true)::text', b));
  perform pg_temp.does(w, 1, 'the drawer is opened', format('select public.counter_session_open_v1(%L, gen_random_uuid(), %L, 5000, null)::text', b, (select id from public.counter_tills where workspace_id = b)));
  perform pg_temp.sells(w, 'r-1');
end $f$;
create function pg_temp.last_day(w int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w);
begin
  perform pg_temp.sells(w, 'r-2');
  perform pg_temp.does(w, 1, 'the drawer is counted', format('select public.counter_session_close_v1(%L, gen_random_uuid(), %L, 7400, null, null, 0)::text', b, (select id from public.counter_till_sessions where workspace_id = b)));
  perform pg_temp.does(w, 1, 'the day is closed', format('select public.counter_day_close_v1(%L, gen_random_uuid(), null, ''2031-01-31'')::text', b));
  perform pg_temp.does(w, 1, 'a payment', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2031-01-31'')', b, pg_temp.u(202 + 10 * w)));
end $f$;
create function pg_temp.breaks() returns trigger language plpgsql as $f$ begin raise exception 'a planned failure' using errcode = 'DKG07'; end $f$;
create trigger breaks before insert on public.expense_occurrences for each row when (new.workspace_id = '15430000-0000-4000-8000-000000000103' and new.due_on = '2031-01-15') execute function pg_temp.breaks();
create trigger breaks before insert on public.billing_refusals for each row when (new.member_id is not null and new.workspace_id = '15430000-0000-4000-8000-000000000103') execute function pg_temp.breaks();
do $$ begin perform pg_temp.first_day(w) from generate_series(1, 3) w; end $$;
select is(pg_temp.runs(1, '2031-01-31T10:00'), 'through', 'the month in one change');
select is((select string_agg(distinct pg_temp.runs(2, d + time '10:00'), ' ') from generate_series(date '2031-01-02', '2031-01-31', '1 day') x(t), lateral (select t::date as d) y), 'through', 'the month in thirty');
select is(pg_temp.runs(3, '2031-01-31T10:00'), '2031-01-15 deskilo-expense-schedules', 'the third stops at the rent of the fifteenth');
select is((select stands_at from public.workspace_clocks where workspace_id = pg_temp.u(103)), '2031-01-14 10:00+01', 'and stands on the day before, its drawer still open');
select is(pg_temp.runs(3, null), '2031-01-15 deskilo-expense-schedules', 'tried again before the repair it stops again');
drop trigger breaks on public.expense_occurrences;
drop trigger breaks on public.billing_refusals;
select is(pg_temp.runs(3, null), 'through', 'after the repair it goes on to the end');
do $$ begin perform pg_temp.last_day(w) from generate_series(1, 3) w; end $$;

-- ── every table of the three, without the evidence columns ──
create temp table raw (w int, tab text, n int generated always as identity, j jsonb);
do $do$
declare t record;
begin
  for t in select c.relname as name from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname not like 'workspace\_clock%' order by 1 loop
    execute format('insert into raw (w, tab, j) select (select n from generate_series(1, 3) n where pg_temp.u(100 + n) = line.workspace_id), %L, to_jsonb(line) - public.system_column_names() || case when to_jsonb(line) ? ''happened_at'' then jsonb_build_object(''happened_at'', coalesce(to_jsonb(line) ->> ''happened_at'', to_jsonb(line) ->> ''created_datetime'')) else ''{}'' end from public.%I line where line.workspace_id in (%L, %L, %L)',
      t.name, t.name, pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
  end loop;
end $do$;
-- the number of a payment slip comes from one counter for all businesses
update raw set j = j #- '{legal_snapshot,qrr}' where tab = 'invoices';
create temp table known (branch int, columns text);
insert into known values
(0, 'session_notice_attempts.net_request_id billing_runs.ran_at invoice_issue_notices.net_request_id invoice_issue_notices.queued_at invoice_maturities.created_at member_term_changes.seq provenance_envelopes.produced_at
     realtime_deletions.id reminder_attempts.at reminder_attempts.created_at reminder_attempts.net_request_id reminder_intents.created_at reminder_intents.prepared_at services.created_at');
create temp view listed as select branch, c as col from known, regexp_split_to_table(columns, '\s+') c;
-- an id is replaced by the table it leads to and the place of its row there, a moment is cut to its minute, a hash is only one: as in 1530
create temp table ids (id text primary key, name text);
insert into ids select pg_temp.u(n)::text, 'person ' || n from generate_series(1, 4) n;
insert into ids select pg_temp.u(100 + w)::text, 'business' from generate_series(1, 3) w;
insert into ids select pg_temp.u(500 + w)::text, 'site' from generate_series(1, 3) w;
insert into ids select pg_temp.u(200 + 10 * w + n)::text, 'member ' || n from generate_series(1, 3) w, generate_series(1, 4) n;
insert into ids select distinct on (j ->> 'id') j ->> 'id', tab from raw where j ->> 'id' ~ '^[0-9a-f]{8}-' order by j ->> 'id' on conflict do nothing;
create function pg_temp.plain(p text, p_moments boolean) returns text language plpgsql as $f$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(p, '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', 'g') x loop
    p := replace(p, m, coalesce((select i.name from ids i where i.id = m), 'an id'));
  end loop;
  p := regexp_replace(p, '[0-9a-f]{32,}', 'a hash', 'g');
  return regexp_replace(p, '(\d{4}-\d\d-\d\d[T ]\d\d:\d\d):\d\d(\.\d+)?([+-]\d\d(:\d\d)?|Z)?', case when p_moments then '\1' else 'a moment' end, 'g');
end $f$;
-- The place comes from what must be the same: a counter of the whole server would sort 10 before 9 and change the places of two rows.
with placed as (select j ->> 'id' as id, tab, dense_rank() over (partition by w, tab order by pg_temp.plain((j - array(select split_part(l.col, '.', 2) from listed l where split_part(l.col, '.', 1) = tab))::text, false)) as place from raw where j ? 'id')
update ids i set name = p.tab || ' ' || p.place from placed p where p.id = i.id and i.name = p.tab;
create temp table cells as select r.w, r.tab, r.n, r.tab || '.' || e.key as col, pg_temp.plain(e.value::text, true) as val from raw r, jsonb_each(r.j) e;
create temp view columns_of as select w, col, string_agg(val, ' ' order by val collate "C") as v from cells group by 1, 2;
select is((select coalesce(string_agg(coalesce(a.col, b.col) || ': ' || left(coalesce(a.v, 'none'), 80) || ' / ' || left(coalesce(b.v, 'none'), 80), E'\n' order by coalesce(a.col, b.col) collate "C"), '')
    from (select * from columns_of where w = 1) a full join (select * from columns_of c where c.w = x.w) b on b.col = a.col where a.v is distinct from b.v and coalesce(a.col, b.col) not in (select col from listed)), '',
  case x.w when 2 then 'thirty changes of a day' else 'a month with a day that stopped' end || ' give what one change gives') from generate_series(2, 3) x(w);
select is((select string_agg(what || ': ' || answer, ', ' order by step) from answers where answer like 'ERR%'), null, 'no step is refused');
select is((select concat_ws(' | ',
    (select string_agg(i.period, ', ' order by i.period) from public.invoices i where i.workspace_id = pg_temp.u(100 + w) and i.kind = 'subscription'),
    (select string_agg(to_char(o.due_on, 'DD'), ' ' order by o.due_on) from public.expense_occurrences o where o.workspace_id = pg_temp.u(100 + w)),
    (select string_agg(r.level || ' ' || (r.sent_at at time zone 'Europe/Paris')::date, ', ' order by r.sent_at) from public.invoice_reminders r where r.workspace_id = pg_temp.u(100 + w)),
    (select string_agg(c.state || ' ' || c.applied_on, ', ') from public.member_term_changes c where c.workspace_id = pg_temp.u(100 + w) and c.source = 'scheduled'),
    (select string_agg(r.status || ' ' || to_char(r.starts_at, 'DD'), ', ' order by r.starts_at) from public.reservations r where r.workspace_id = pg_temp.u(100 + w)),
    (select string_agg(b.state, ', ' order by b.member_id) from public.session_bookings b where b.workspace_id = pg_temp.u(100 + w)),
    (select (count(*) > 8)::text from public.sessions s where s.workspace_id = pg_temp.u(100 + w) and s.origin <> 'single'),
    (select count(*) || ' receipts' from public.counter_receipts r where r.workspace_id = pg_temp.u(100 + w) and r.number is not null),
    (select count(*) || ' day closed' from public.counter_day_closes r where r.workspace_id = pg_temp.u(100 + w)))), '2030-12, 2031-01 | 06 13 15 20 27 | 1 2031-01-06, 2 2031-01-20 | applied 2031-01-20 | reserved 08, reserved 31 | no_show, waiting | true | 2 receipts | 1 day closed', 'business ' || w || ' has its bills, rents, reminders, bookings, classes and its till') from generate_series(1, 3) w;

-- ── before the business was created ──
create temp table early (page text, answer text);
select is(pg_temp.runs(1, '2019-03-05T10:00'), 'through', 'a day long before the business was created can be chosen');
do $do$
declare p record; v text;
begin
  for p in select f.proname as name, pg_get_function_identity_arguments(f.oid) as args from pg_proc f where f.pronamespace = 'public'::regnamespace and f.prorettype = 'jsonb'::regtype and f.pronargs - f.pronargdefaults = 3 and f.proname like 'kpi\_%' and has_function_privilege('authenticated', f.oid, 'execute') order by 1 loop
    if p.args = 'p_workspace_id uuid, p_from text, p_to text' then
      v := pg_temp.as_(1, format('select public.%I(%L, ''2019-01'', ''2019-03'')::text', p.name, pg_temp.u(101))); insert into early values (p.name, v);
    end if;
  end loop;
  insert into early select x.page, pg_temp.as_(1, format(x.call, pg_temp.u(101))) from (values ('overview', 'select public.my_businesses_summary_v1()::text'), ('waiting', 'select public.workspace_waiting_v1(%L)::text'), ('mine', 'select public.my_waiting_v1()::text'),
    ('clock', 'select public.workspace_clock_days_v1(%L)::text'), ('calendar', 'select to_jsonb(public.calendar_items(%L, ''2019-03-01'', ''2019-04-01''))::text')) x(page, call);
end $do$;
select ok((select count(*) > 10 from early), 'the pages were asked');
select is((select string_agg(page || ': ' || answer, ', ') from early where answer like 'ERR%' and answer !~ '^ERR (0A000|DKN01|42501) .*(\moff\M|not enabled)'), null, 'and none fails for the time before it');
select * from finish();
rollback;
