-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4735 M1: the person's own calendar. In the business where they are a member they read their bookings (not a
-- cancelled one, not another member's), the request they wait on and the decision taken on another, each without a title and with what it is about; from the business
-- that bills them through a grant they accepted they read the invoice on its issue and due days and its reminder, with
-- its amount; not an invoice voided, not one of a subject they hold no grant for, not one behind a revoked grant.
-- A stranger reads nothing; an assistant, an anonymous caller and a period that is no period are refused; pages follow
-- one another without a gap or a repeat. In each business the person leads a class, once, with their role; where they may
-- read the project book and the book is on, the dated work and the first and last day of each project, by title alone.
-- Rolled back.
begin;
select plan(44);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_p uuid := '00000000-0000-4000-8000-0000047350a1';
  u_o uuid := '00000000-0000-4000-8000-0000047350a2';
  u_x uuid := '00000000-0000-4000-8000-0000047350a3';
  ws_a uuid; ws_b uuid; ws_c uuid; m_p uuid; m_o uuid; m_ob uuid; m_oc uuid; s_b uuid; s_b2 uuid; s_c uuid;
  inv uuid; t timestamptz := date_trunc('day', now()) + make_interval(hours => 9);
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'mecal-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_p, u_o, u_x]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Calendar home', 'FR', 'EUR', 'Europe/Paris', u_o) returning id into ws_a;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Calendar seller', 'FR', 'EUR', 'Europe/Paris', u_o) returning id into ws_b;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Calendar former seller', 'FR', 'EUR', 'Europe/Paris', u_o) returning id into ws_c;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws_a, u_o, true, true, 'active', '2026-01-01'), (ws_a, u_p, false, false, 'active', '2026-01-01'),
         (ws_b, u_o, true, true, 'active', '2026-01-01'), (ws_c, u_o, true, true, 'active', '2026-01-01');
  select id into m_p from public.members where workspace_id = ws_a and user_id = u_p;
  select id into m_o from public.members where workspace_id = ws_a and user_id = u_o;
  select id into m_ob from public.members where workspace_id = ws_b and user_id = u_o;
  select id into m_oc from public.members where workspace_id = ws_c and user_id = u_o;

  -- ws_a: the person's booking, a cancelled one, the owner's
  insert into public.reservations (workspace_id, member_id, starts_at, ends_at, status, space_label)
  values (ws_a, m_p, t + make_interval(days => 1), t + make_interval(days => 1, hours => 8), 'reserved', 'Desk 4'),
         (ws_a, m_p, t + make_interval(days => 2), t + make_interval(days => 2, hours => 8), 'cancelled', 'Desk 5'),
         (ws_a, m_o, t + make_interval(days => 1), t + make_interval(days => 1, hours => 8), 'reserved', 'Desk 6');
  -- ws_a: a request that waits, one decided
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at)
  values (ws_a, 'expense', 'submitted', m_p, m_p, '{}'::jsonb, 'pending', t - make_interval(days => 1));
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at,
                             decided_at)
  values (ws_a, 'quota', 'submitted', m_p, m_p, '{}'::jsonb, 'confirmed', t - make_interval(days => 3),
          t - make_interval(days => 2));

  -- ws_b: two billing subjects; the person holds a grant for the first only
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws_b, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s_b;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws_b, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s_b2;
  insert into public.billing_access_grants (workspace_id, financial_subject_id, purpose, code, request_id, inviter_user_id,
                                            invited_at, expires_at, principal_user_id, accepted_at)
  values (ws_b, s_b, 'billing_documents', 'mecal-b', gen_random_uuid(), u_o, now(), now() + make_interval(days => 7), u_p, now());
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at, kind, source,
                               service_date, due_on)
  values (ws_b, s_b, m_ob, 'CB-1', 'Studio rent', '[]'::jsonb, 12000, 'EUR', 'P', 'Calendar seller', 'O', 'sig', null,
          t - make_interval(days => 4), 'full', 'standalone', public.workspace_today(ws_b) - 4, public.workspace_today(ws_b) + 6)
  returning id into inv;
  insert into public.invoice_reminders (workspace_id, invoice_id, sent_at, by_name, automatic, level)
  values (ws_b, inv, t - make_interval(days => 1), 'O', true, 1);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at, kind, source,
                               service_date, due_on, voided_at, voided_by_name)
  values (ws_b, s_b, m_ob, 'CB-2', 'Voided', '[]'::jsonb, 5000, 'EUR', 'P', 'Calendar seller', 'O', 'sig', null,
          t - make_interval(days => 4), 'full', 'standalone', public.workspace_today(ws_b) - 4, public.workspace_today(ws_b) + 6, now(), 'O'),
         (ws_b, s_b2, m_ob, 'CB-3', 'Not theirs', '[]'::jsonb, 7000, 'EUR', 'Q', 'Calendar seller', 'O', 'sig', null,
          t - make_interval(days => 4), 'full', 'standalone', public.workspace_today(ws_b) - 4, public.workspace_today(ws_b) + 6, null, '');

  -- ws_c: a grant the person accepted, then revoked
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws_c, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s_c;
  insert into public.billing_access_grants (workspace_id, financial_subject_id, purpose, code, request_id, inviter_user_id,
                                            invited_at, expires_at, principal_user_id, accepted_at, revoked_at,
                                            revoked_by_user_id)
  values (ws_c, s_c, 'billing_documents', 'mecal-c', gen_random_uuid(), u_o, now(), now() + make_interval(days => 7), u_p, now(),
          now(), u_p);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at, kind, source,
                               service_date, due_on)
  values (ws_c, s_c, m_oc, 'CC-1', 'Revoked', '[]'::jsonb, 9000, 'EUR', 'P', 'Calendar former seller', 'O', 'sig', null,
          t - make_interval(days => 4), 'full', 'standalone', public.workspace_today(ws_b) - 4, public.workspace_today(ws_b) + 6);
end;
$seed$;
select pg_temp.seed();

create or replace function pg_temp.act(p_user text, p_extra jsonb default '{}') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', '00000000-0000-4000-8000-0000047350' || p_user, 'role', 'authenticated') || p_extra)::text,
    true);
end $$;
create or replace function pg_temp.cal(p_limit integer default 200, p_after_at timestamptz default null,
                                       p_after_key text default null) returns jsonb language sql as $$
  select public.me_calendar_v1(now() - make_interval(days => 30), now() + make_interval(days => 30), p_after_at, p_after_key,
                               p_limit)
$$;
create or replace function pg_temp.kinds(p_title text) returns text language sql as $$
  select coalesce(string_agg(i ->> 'kind', ',' order by i ->> 'kind'), '')
    from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'title' = p_title
$$;
-- what the calendar says of the dates of [p_kind]: the title, what each is about, how it stands
create or replace function pg_temp.about(p_kind text) returns text language sql as $$
  select string_agg((i ->> 'title') || '|' || coalesce(i ->> 'about', 'nothing') || '|' || (i ->> 'state'), ',' order by i ->> 'key')
    from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'kind' = p_kind
$$;
create or replace function pg_temp.refusal_code(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.act('a1');
set local role authenticated;

-- ── where the person is a member ─────────────────────────────────────────
select is(pg_temp.kinds('Desk 4'), 'booking', 'the person reads their booking');
select is(pg_temp.kinds('Desk 5'), '', 'not their cancelled one');
select is(pg_temp.kinds('Desk 6'), '', 'nor another member''s');
select is(pg_temp.about('request'), '|{"type": "expense", "action": "submitted"}|pending',
          'the request they wait on: no title, and beside it what it is about');
select is(pg_temp.about('decision'), '|{"type": "quota", "action": "submitted"}|confirmed', 'and the decision taken on another');
select is((select count(*) from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'title' ~ '^[a-z_]+\.[a-z_]+$'), 0::bigint,
          'no date is titled by a type and an action');
select is((select count(*) from jsonb_array_elements(pg_temp.cal() -> 'items') i
            where i ->> 'kind' not in ('request', 'decision') and i -> 'about' <> 'null'::jsonb), 0::bigint,
          'no other date is about a request');
select is((select count(*) from jsonb_array_elements(pg_temp.cal() -> 'items') i where not i ? 'about'), 0::bigint,
          'and every date has the key, so that a reader finds it');
select is((select bool_and((i ->> 'member')::boolean) and bool_and(i ->> 'amount_minor' is null)
             from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'business' = 'Calendar home'),
          true, 'there, as a member, with no amount');

-- ── from the business that bills them ────────────────────────────────────
select is(pg_temp.kinds('Studio rent'), 'invoice,invoice_due,reminder',
          'the invoice they received, on its issue and due days, and its reminder');
select is((select string_agg(distinct (i ->> 'member') || ' ' || coalesce(i ->> 'amount_minor', '-') || ' ' || (i ->> 'number'),
                             ',')
             from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'title' = 'Studio rent'
              and i ->> 'kind' <> 'reminder'),
          'false 12000 CB-1', 'not as a member, with the amount and the number they received');
select is(pg_temp.kinds('Voided'), '', 'not an invoice voided');
select is(pg_temp.kinds('Not theirs'), '', 'not one of a subject they hold no grant for');
select is(pg_temp.kinds('Revoked'), '', 'not one behind a grant revoked');

-- ── another person ───────────────────────────────────────────────────────
select pg_temp.act('a3');
select is(jsonb_array_length(pg_temp.cal() -> 'items'), 0, 'a stranger reads nothing');

-- ── refusals ─────────────────────────────────────────────────────────────
select pg_temp.act('a1', '{"client_id": "assistant"}'::jsonb);
select is(pg_temp.refusal_code($$select pg_temp.cal()$$), 'DKN01', 'an assistant acting for the person is refused');
select pg_temp.act('a1');
select is(pg_temp.refusal_code($$select public.me_calendar_v1(now(), now() - make_interval(days => 1))$$), 'DKN02',
          'a period ending before it starts is refused');
select is(pg_temp.refusal_code($$select public.me_calendar_v1(now(), now() + make_interval(days => 367))$$), 'DKN02',
          'a period of more than 366 days is refused');
reset role;
select set_config('request.jwt.claims', '', true);
set local role authenticated;
select is(pg_temp.refusal_code($$select pg_temp.cal()$$), 'DKN01', 'nobody signed in is refused');
reset role;

-- ── pages ────────────────────────────────────────────────────────────────
select pg_temp.act('a1');
set local role authenticated;
select is(jsonb_array_length(pg_temp.cal(2) -> 'items'), 2, 'a page holds what was asked');
select is((select (pg_temp.cal(2) -> 'next') is not null), true, 'and says where the next one starts');
select is((select string_agg(i ->> 'key', ',' order by n)
             from (select i, n from jsonb_array_elements(
                     (select (p1 -> 'items') || (pg_temp.cal(200, (p1 -> 'next' ->> 'at')::timestamptz, p1 -> 'next' ->> 'key')
                                                 -> 'items')
                        from (select pg_temp.cal(2) as p1) x)) with ordinality as e(i, n)) y),
          (select string_agg(i ->> 'key', ',' order by n)
             from jsonb_array_elements(pg_temp.cal() -> 'items') with ordinality as e(i, n)),
          'the pages follow one another without a gap or a repeat');
reset role;

-- ── the classes one leads and the projects, in every business ────────────
-- Studio (Paris) and Office (New York): the person's own, the book on; Quiet: their own, the book off; Guest: the book on,
-- the person a plain member. The day everything is counted from is two days ahead of the business's own today.
create temp table w (name text primary key, id uuid, owner uuid, me uuid);
create temp table d (n int primary key, day date);
grant select on w, d to authenticated;
select set_config('request.jwt.claims', '', true);
do $seed$
declare
  u_p uuid := '00000000-0000-4000-8000-0000047350a4';
  u_h uuid := '00000000-0000-4000-8000-0000047350a5';
  r record; v_ws uuid; v_o uuid; v_m uuid;
begin
  insert into d select n, (now() at time zone 'UTC')::date + n from generate_series(0, 12) n;
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'mecal-' || u || '@deskilo.test', '', now(), now(), now() from unnest(array[u_p, u_h]) u;
  for r in select * from (values
      ('Studio', 'FR', 'EUR', 'Europe/Paris', '{"services": true, "sessions": true, "standaloneInvoicing": true, "purchases": true}'::jsonb, true),
      ('Office', 'US', 'USD', 'America/New_York', '{"services": true, "sessions": true, "standaloneInvoicing": true}'::jsonb, true),
      ('Quiet', 'FR', 'EUR', 'Europe/Paris', '{"standaloneInvoicing": false}'::jsonb, true),
      ('Guest', 'FR', 'EUR', 'Europe/Paris', '{"standaloneInvoicing": true}'::jsonb, false)) v(name, cc, cur, tz, flags, mine) loop
    insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
    values (r.name, r.cc, r.cur, r.tz, '00000000-0000-4000-8000-0000047350a2', r.flags) returning id into v_ws;
    insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
    values (v_ws, '00000000-0000-4000-8000-0000047350a2', true, true, 'active', '2026-01-01') returning id into v_o;
    insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
    values (v_ws, u_p, r.mine, r.mine, 'active', '2026-01-01') returning id into v_m;
    insert into w values (r.name, v_ws, v_o, v_m);
    insert into public.freelance_projects (id, workspace_id, customer, title, category, starts, ends, budget)
    values (gen_random_uuid(), v_ws, v_o, 'Fair of ' || r.name, 'Design', (select day from d where n = 2),
            case when r.name <> 'Office' then (select day from d where n = 6) end, 4321);
  end loop;
  insert into public.suppliers (id, workspace_id, supplier_number, name)
  select '00000000-0000-4000-8000-000004735601', id, '1', 'Partner Nord' from w where name = 'Studio';
  insert into public.project_entries (id, workspace_id, project, kind, label, supplier, day, at_time, minutes, sell, cost)
  select e.id::uuid, p.workspace_id, p.id, e.kind, e.label, e.supplier::uuid, d.day,
         case when e.hour is not null then (d.day + e.hour) at time zone 'Europe/Paris' end, e.minutes, e.sell, e.cost
    from (values ('00000000-0000-4000-8000-000004735701', 'Event', 'Kick-off', null, 3, time '14:00', 90, null, null),
                 ('00000000-0000-4000-8000-000004735702', 'Sale', 'Posters', null, 3, null, 1, 120, null),
                 ('00000000-0000-4000-8000-000004735703', 'Time', 'Partner hours', '00000000-0000-4000-8000-000004735601', 3, null, 60, 90, 40))
         e(id, kind, label, supplier, n, hour, minutes, sell, cost)
    join d on d.n = e.n join public.freelance_projects p on p.title = 'Fair of Studio';
  -- who may issue invoices there, but not read what is bought
  update public.workspaces set role_permissions = '{"admin": ["issueInvoices"]}' where name = 'Studio';
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  select id, u_h, false, true, 'active', '2026-01-01' from w where name = 'Studio';

  -- a class in each of the first two: the person is its second teacher in one and its organiser in the other
  insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
  select gen_random_uuid(), id, 'Flow ' || name, 1500, 60, 'class', 12, 'on_site' from w where name in ('Studio', 'Office');
  insert into public.session_rooms (id, workspace_id, name, kind, capacity)
  select gen_random_uuid(), id, 'Room', 'yoga', 12 from w where name in ('Studio', 'Office');
  insert into public.session_practitioners (workspace_id, display_name, member_id)
  select id, 'Lead', owner from w where name in ('Studio', 'Office') union all
  select id, 'Second', me from w where name in ('Studio', 'Office');
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
  select p.workspace_id, p.id, s.id from public.session_practitioners p join public.services s on s.workspace_id = p.workspace_id
    join w on w.id = p.workspace_id;
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
  select w.id, s.id, p.id, rm.id, (d.day + time '10:00') at time zone 'UTC', (d.day + time '11:00') at time zone 'UTC', 8, 'single', 'scheduled'
    from w join public.services s on s.workspace_id = w.id
    join public.session_practitioners p on p.workspace_id = w.id and p.display_name = 'Lead'
    join public.session_rooms rm on rm.workspace_id = w.id join d on d.n = 3;
  insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position)
  select w.id, s.id, p.id, case w.name when 'Studio' then 'teacher' else 'organiser' end, 1
    from w join public.sessions s on s.workspace_id = w.id
    join public.session_practitioners p on p.workspace_id = w.id and p.display_name = 'Second';
end $seed$;

create temp table projects as select id from public.freelance_projects;
grant select on projects to authenticated;

-- the dates of [p_kind], as "business: title state/role on +day" in the order of the calendar; a timed one with its hour
create function pg_temp.seen(p_kind text, p_items jsonb default null) returns text[] language sql as $f$
  select coalesce(array_agg((i ->> 'business') || ': ' || (i ->> 'title') || ' ' || coalesce(i ->> 'role', i ->> 'state') || ' +'
                    || (select n from d where day = (i ->> 'day')::date)
                    || case when (i ->> 'all_day')::boolean then '' else to_char((i ->> 'at')::timestamptz at time zone 'Europe/Paris', ' HH24:MI') end
                    order by i ->> 'business', (i ->> 'at')::timestamptz, i ->> 'title'), '{}')
    from jsonb_array_elements(coalesce(p_items, pg_temp.cal() -> 'items')) i where i ->> 'kind' = p_kind
$f$;
-- every date read one page of [p_limit] at a time
create function pg_temp.paged(p_limit integer) returns jsonb language plpgsql as $f$
declare v jsonb := pg_temp.cal(p_limit); v_all jsonb := '[]'; n int := 0;
begin
  loop
    v_all := v_all || (v -> 'items'); n := n + 1;
    exit when jsonb_typeof(v -> 'next') = 'null' or n > 100;
    v := pg_temp.cal(p_limit, (v -> 'next' ->> 'at')::timestamptz, v -> 'next' ->> 'key');
  end loop;
  return v_all;
end $f$;
-- the all-day dates a reader whose clock is [p_offset] hours from UTC is answered for the one day +[p_n] of theirs
create function pg_temp.on_day(p_n int, p_offset int) returns bigint language sql as $f$
  select count(*) from jsonb_array_elements(public.me_calendar_v1(
           (select day from d where n = p_n)::timestamp at time zone 'UTC' - make_interval(hours => p_offset),
           (select day from d where n = p_n + 1)::timestamp at time zone 'UTC' - make_interval(hours => p_offset)) -> 'items') i
   where (i ->> 'all_day')::boolean and (i ->> 'day')::date = (select day from d where n = p_n)
$f$;
-- whether the project book itself answers the caller in [p_name]
create function pg_temp.book_opens(p_name text) returns boolean language plpgsql as $f$
begin perform public.project_work_v1((select id from w where name = p_name), 'list', '{}'); return true;
exception when others then return false; end $f$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.act('a4');
set local role authenticated;
select is((select array_agg(regexp_replace(x, ' \d\d:\d\d$', '')) from unnest(pg_temp.seen('teaching')) x),
          array['Office: Flow Office organiser +3', 'Studio: Flow Studio teacher +3'],
          'the classes the person leads in two businesses, each once, with their role');
select is(pg_temp.seen('project'),
          array['Office: Fair of Office first +2',
                'Studio: Fair of Studio first +2', 'Studio: Partner hours entry +3', 'Studio: Posters entry +3',
                'Studio: Kick-off entry +3 14:00', 'Studio: Fair of Studio last +6'],
          'the projects of two businesses: a timed entry at its hour, the others all day, the first and the last day, only the '
          'first of one without an end; none where the book is off or the person may not read it');
select is((select count(*) from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'kind' = 'project'
            and (num_nonnulls(i ->> 'amount_minor', i ->> 'currency', i ->> 'number') > 0 or not (i ->> 'member')::boolean)), 0::bigint,
          'a project names no amount and no number');
select is((select count(*) from jsonb_array_elements(pg_temp.cal() -> 'items') i
            where i ->> 'kind' = 'project' and not exists (select 1 from projects p where p.id::text = i ->> 'id')), 0::bigint,
          'and its id is the project a tap opens');
select is((select count(*) from jsonb_array_elements(pg_temp.cal() -> 'items') i
            where (i ->> 'all_day')::boolean and i ->> 'until' is not null), 0::bigint, 'an all-day date has no hour to end at');
select is((select array_agg(w.name order by w.name) from w where pg_temp.book_opens(w.name)), array['Office', 'Studio'],
          'the same businesses as the project book itself opens in');

-- ── all-day and timed dates paged ──
select is(jsonb_array_length(pg_temp.paged(1)), 8, 'read one by one, every date comes');
select is((select count(distinct i ->> 'key') from jsonb_array_elements(pg_temp.paged(1)) i), 8::bigint, 'and none twice');
select is(pg_temp.seen('project', pg_temp.paged(3)), pg_temp.seen('project'), 'three by three, the same dates');

-- ── a business's day is its own, whatever the reader's clock ──
select is((select array_agg(pg_temp.on_day(2, h) order by h) from unnest(array[-12, -5, 0, 1, 14]) h), array[2, 2, 2, 2, 2]::bigint[],
          'the day of both businesses is answered to a reader on any clock');
select is((select array_agg(pg_temp.on_day(6, h) order by h) from unnest(array[-12, 14]) h), array[1, 1]::bigint[], 'the last day too');

-- ── who may not read what is bought ──
select pg_temp.act('a5');
select is(pg_temp.seen('project'),
          array['Studio: Fair of Studio first +2', 'Studio: Posters entry +3', 'Studio: Kick-off entry +3 14:00', 'Studio: Fair of Studio last +6'],
          'without the right to purchases a partner''s work stays out, as in the project book');
select is(pg_temp.seen('teaching'), '{}'::text[], 'and who leads nothing has no class');
reset role;

-- ── moved ──
create temp table before as select null::text as key limit 0;
grant all on before to authenticated;
select pg_temp.act('a4');
set local role authenticated;
do $$ begin insert into before select i ->> 'key' from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'kind' = 'project'; end $$;
reset role;
update public.project_entries e set day = d.day, at_time = e.at_time + make_interval(days => 2) from d
 where d.n = 5 and e.label in ('Kick-off', 'Posters');
update public.freelance_projects set ends = (select day from d where n = 8) where title = 'Fair of Studio';
update public.sessions s set starts_at = s.starts_at + make_interval(days => 2), ends_at = s.ends_at + make_interval(days => 2)
  from w where w.id = s.workspace_id;
set local role authenticated;
select is(pg_temp.seen('project'),
          array['Office: Fair of Office first +2',
                'Studio: Fair of Studio first +2', 'Studio: Partner hours entry +3', 'Studio: Posters entry +5',
                'Studio: Kick-off entry +5 14:00', 'Studio: Fair of Studio last +8'], 'what moved shows once, on its new day');
select is((select array_agg(i ->> 'key' order by i ->> 'key') from jsonb_array_elements(pg_temp.cal() -> 'items') i where i ->> 'kind' = 'project'),
          (select array_agg(key order by key) from before), 'and keeps its key');
select is(cardinality(pg_temp.seen('teaching')), 2, 'a class moved shows once');
reset role;

-- ── access lost ──
update public.members set is_owner = false, is_admin = false where id = (select me from w where name = 'Studio');
set local role authenticated;
select is(pg_temp.seen('project'), array['Office: Fair of Office first +2'], 'without the right, that business''s projects are gone');
select is((select array_agg(w.name order by w.name) from w where pg_temp.book_opens(w.name)), array['Office'], 'as its project book is');
reset role;
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": false}' where name = 'Office';
set local role authenticated;
select is(pg_temp.seen('project'), '{}'::text[], 'the book switched off, no project is left');
reset role;
update public.members set status = 'exited' where id = (select me from w where name = 'Studio');
delete from public.session_leaders l using public.session_practitioners p, w
 where p.id = l.practitioner_id and p.member_id = w.me and w.name = 'Office';
set local role authenticated;
select is(pg_temp.seen('teaching'), '{}'::text[], 'nor a class where the person is no longer a member, or no longer leads');
select is(pg_temp.refusal_code($$select public.project_book_readable_by((select me from w where name = 'Office'))$$), '42501',
          'nobody asks for another member whether they may read the book');
reset role;
select is(public.project_book_readable_by(null), false, 'and nobody reads none');

select * from finish();
rollback;
