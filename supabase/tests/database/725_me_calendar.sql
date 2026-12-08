-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4735 M1: the person's own calendar. In the business where they are a member they read their bookings (not a
-- cancelled one, not another member's), the request they wait on and the decision taken on another; from the business
-- that bills them through a grant they accepted they read the invoice on its issue and due days and its reminder, with
-- its amount; not an invoice voided, not one of a subject they hold no grant for, not one behind a revoked grant.
-- A stranger reads nothing; an assistant, an anonymous caller and a period that is no period are refused; pages follow
-- one another without a gap or a repeat. Rolled back.
begin;
select plan(19);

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
create or replace function pg_temp.refusal_code(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.act('a1');
set local role authenticated;

-- ── where the person is a member ─────────────────────────────────────────
select is(pg_temp.kinds('Desk 4'), 'booking', 'the person reads their booking');
select is(pg_temp.kinds('Desk 5'), '', 'not their cancelled one');
select is(pg_temp.kinds('Desk 6'), '', 'nor another member''s');
select is(pg_temp.kinds('expense.submitted'), 'request', 'the request they wait on');
select is(pg_temp.kinds('quota.submitted'), 'decision', 'and the decision taken on another');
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

select * from finish();
rollback;
