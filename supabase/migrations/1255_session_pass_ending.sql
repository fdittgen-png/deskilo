-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one setting; one notice kind and its event type; session_notices gains the holding a notice speaks about and may
--  name no session for this kind only; three new functions; the notice judge patched at one anchor and the dispatcher
--  at three; the choices restated; an app of the last release reads the type as an unknown entry and skips the choice it
--  does not know)
--
-- #3639 (studio S10, "your pass ends soon") -- a person who holds a session pass is told, in their account and by push,
-- through the same outbox as the other session notices, that it ends soon:
--   * `session_pass_ending`: an active holding with an end date (a pass, a trial, a membership sold for a time) whose end
--     comes within sessions.pass_ending_lead_days of the business's today, with sessions left. It is about the holding,
--     not a session: session_notices.entitlement_id names it and session_id stays empty for this kind only. One notice
--     per holding and end (its occasion is the end date): a holding whose end moves, by a freeze, is told again for its
--     new end when that one comes near.
--   * Nobody is told about a holding that goes on after its end: a later holding of the same product bought (or waiting
--     for its payment) that ends after it or never, or a subscription still running that bills the next period. A
--     holding mirrored from the coworking carnets is told by the carnets, never here.
--   * The minute's job queues what came due, then judges each one again just before the send: the holding still active
--     with sessions left, its end what the notice speaks about, not renewed or extended since, not over, and the
--     person's own choice (the new optional kind, offered while the business sells session passes; no row is yes).
-- Nothing here changes a holding.

-- ── 1. the lead time ────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.pass_ending_lead_days', 'int', '7'::jsonb, 0, 90, 'days', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session notices (#3639)', 'How many days before a pass, a trial or a membership sold for a time ends its holder is told it ends soon, in their account and by push, unless they renewed it. 0 tells nobody.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 2. the kind ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: the person told, and whoever manages the services (as session_notices since 1078)
alter table public.session_notices drop constraint if exists session_notices_kind_check;
alter table public.session_notices
  add constraint session_notices_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending')),
  -- the holding a notice about a pass speaks about; a notice goes with the holding it names
  add column if not exists entitlement_id uuid,
  alter column session_id drop not null;
alter table public.session_notices drop constraint if exists session_notices_entitlement_fk;
alter table public.session_notices add constraint session_notices_entitlement_fk
  foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id) on delete cascade;
-- only the notice about a pass names no session, and it always names its holding
alter table public.session_notices drop constraint if exists session_notices_session_named;
alter table public.session_notices add constraint session_notices_session_named
  check ((kind = 'session_pass_ending') = (session_id is null)
         and (kind = 'session_pass_ending') = (entitlement_id is not null));
alter table public.session_notices drop constraint if exists session_notices_booking_named;
alter table public.session_notices add constraint session_notices_booking_named
  check (booking_id is not null or kind in ('session_below_minimum', 'session_pass_ending'));
-- a notice about a pass is one per holding, kind and end
create unique index if not exists session_notices_entitlement_once
  on public.session_notices (workspace_id, entitlement_id, kind, occasion) where entitlement_id is not null;
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that session_notices has a new column
alter function public.system_columns_stamp() cost 100;

alter table public.session_notice_deliveries drop constraint if exists session_notice_deliveries_kind_check;
alter table public.session_notice_deliveries
  add constraint session_notice_deliveries_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending'));

alter table public.session_notice_choices drop constraint if exists session_notice_choices_kind_check;
alter table public.session_notice_choices
  add constraint session_notice_choices_kind_check
    check (kind in ('session_booked', 'session_reminder', 'session_booked_late', 'session_cancelled_late',
                    'session_below_minimum', 'session_pass_ending'));

-- ── 3. its event type ───────────────────────────────────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('session_pass_ending') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'session_pass_ending'));
    end if;
  end loop;
end
$types$;

-- told, never decided; nobody reads it but the person told
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('session_pass_ending', false, '{}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- one account entry per notice, whatever its kind
drop index if exists public.events_session_notice_once;
create unique index events_session_notice_once on public.events ((payload ->> 'notice_id'))
  where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved',
                 'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending');

-- ── 4. which holdings end soon ──────────────────────────────────────────────────────────────────────────────────────
-- Whether holding [p_e] goes on after its end, so that its end is nothing to warn about: a later holding of the same
-- product, bought or waiting for its payment, not used up, that ends after it or never; or a subscription still running
-- past its end that bills the next period.
create or replace function public.session_pass_renewed(p_e public.session_entitlements)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.session_entitlements o
                  where o.workspace_id = p_e.workspace_id and o.member_id = p_e.member_id
                    and o.product_id = p_e.product_id and o.id <> p_e.id and o.state in ('pending', 'active')
                    and coalesce(o.sessions_left, 1) > 0
                    and (o.valid_until is null or o.valid_until > p_e.valid_until))
      or exists (select 1 from public.session_subscription_periods p
                   join public.session_subscriptions s on s.workspace_id = p.workspace_id and s.id = p.subscription_id
                  where p.workspace_id = p_e.workspace_id and p.entitlement_id = p_e.id
                    and s.state = 'active' and (s.end_date is null or s.end_date > p_e.valid_until))
$fn$;
revoke execute on function public.session_pass_renewed(public.session_entitlements) from public, anon, authenticated;

-- Queues, once per holding and end, what a holder is told when their pass ends within sessions.pass_ending_lead_days of
-- the business's today: an active holding with an end and sessions left, of a person with an account, not mirrored
-- from the coworking carnets, that does not go on after its end, while the business sends session notices and sells
-- passes. Answers how many it queued, at most [p_limit] a run.
create or replace function public.session_pass_endings_queue(p_limit int default 200)
returns int language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_count int;
begin
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, entitlement_id, member_id, occasion,
                                      revision, due_at, facts)
  select e.workspace_id, 'session_pass_ending', null, null, e.id, e.member_id, 'u' || e.valid_until, e.revision, now(),
         jsonb_build_object('pass', e.product ->> 'name', 'valid_until', e.valid_until)
    from public.workspaces w
   cross join lateral (select (public.setting_value(w.id, 'sessions.pass_ending_lead_days') #>> '{}')::int as lead,
                              public.workspace_today(w.id) as today) l
    join public.session_entitlements e
      on e.workspace_id = w.id and e.state = 'active' and e.valid_until between l.today and l.today + l.lead
    join public.members m on m.workspace_id = e.workspace_id and m.id = e.member_id
   where l.lead > 0
     and public.feature_effective(w.id, 'sessionNotices') and public.feature_effective(w.id, 'sessionPasses')
     and e.legacy is null and coalesce(e.sessions_left, 1) > 0
     and m.status = 'active' and m.user_id is not null
     and not exists (select 1 from public.session_notices n
                      where n.workspace_id = e.workspace_id and n.entitlement_id = e.id and n.kind = 'session_pass_ending'
                        and n.occasion = 'u' || e.valid_until)
     and not public.session_pass_renewed(e)
   order by e.valid_until, e.id
   limit p_limit
  on conflict do nothing;
  get diagnostics v_count = row_count;
  return v_count;
end;
$fn$;
revoke execute on function public.session_pass_endings_queue(int) from public, anon, authenticated;

-- ── 5. judged again, then sent ──────────────────────────────────────────────────────────────────────────────────────
-- Why the pass notice [p_n] must not be sent now, or null to send it: the holding as it is just before the send. A
-- holding withdrawn, used up, renewed or extended since (its end is no longer the one told) is superseded; one already
-- over lapsed; a person who turned the kind off declined.
create or replace function public.session_pass_ending_drop_reason(p_n public.session_notices)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_e public.session_entitlements;
begin
  if not public.feature_effective(p_n.workspace_id, 'sessionPasses') then
    return 'feature_off';
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_n.workspace_id and e.id = p_n.entitlement_id;
  if v_e.id is null or v_e.state <> 'active' or v_e.member_id <> p_n.member_id
     or p_n.occasion is distinct from 'u' || v_e.valid_until
     or coalesce(v_e.sessions_left, 1) = 0 or public.session_pass_renewed(v_e) then
    return 'superseded';
  end if;
  if v_e.valid_until < public.workspace_today(p_n.workspace_id) then
    return 'lapsed';
  end if;
  if exists (select 1 from public.session_notice_choices c
              where c.workspace_id = p_n.workspace_id and c.member_id = p_n.member_id and c.kind = p_n.kind
                and not c.enabled) then
    return 'declined';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_pass_ending_drop_reason(public.session_notices) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text;
begin
  -- the judge hands a notice about a pass to its own judge, once its recipient is known to be there
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.session_notice_drop_reason(public.session_notices)'::regprocedure),
    $o$  select * into v_s from public.sessions s where s.workspace_id = p_n.workspace_id and s.id = p_n.session_id;
$o$,
    $n$  if p_n.kind = 'session_pass_ending' then
    return public.session_pass_ending_drop_reason(p_n);
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_n.workspace_id and s.id = p_n.session_id;
$n$);
  if v_def is null then
    raise exception 'session_notice_drop_reason is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the dispatcher queues the passes that came due before it sends, says which holding an entry is about, and keeps
  -- one account entry per notice for the new kind too
  v_def := pg_get_functiondef('public.session_notices_dispatch(int)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_answered := public.session_notice_reconcile();
$o$,
    $n$  v_answered := public.session_notice_reconcile();
  perform public.session_pass_endings_queue(p_limit);
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'paid_back', case when v_n.kind = 'session_called_off' then v_n.facts ? 'paid_kind' end)),$o$,
    $n$'paid_back', case when v_n.kind = 'session_called_off' then v_n.facts ? 'paid_kind' end,
              'entitlement_id', v_n.entitlement_id, 'pass', v_n.facts ->> 'pass',
              'valid_until', v_n.facts ->> 'valid_until')),$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'session_booked_late', 'session_cancelled_late', 'session_below_minimum')$o$,
    $n$'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending')$n$);
  if v_def is null then
    raise exception 'session_notices_dispatch is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── 6. what a person chooses ────────────────────────────────────────────────────────────────────────────────────────
-- Each optional kind and whether the caller gets it: [{kind, enabled}]. The kinds about the sessions one teaches are
-- offered only to a member linked to a practitioner who is not retired; the end of a pass only while the business sells
-- session passes.
-- restates 1254
create or replace function public.session_notice_choices_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member uuid := public.session_notice_chooser(p_workspace_id);
  v_teaches boolean := exists (select 1 from public.session_practitioners p
                                where p.workspace_id = p_workspace_id and p.member_id = v_member and p.retired_at is null);
  v_passes boolean := public.feature_effective(p_workspace_id, 'sessionPasses');
begin
  return (select jsonb_agg(jsonb_build_object('kind', k.kind, 'enabled', coalesce(c.enabled, true)) order by k.ord)
            from (values ('session_booked', 1, false, false), ('session_reminder', 2, false, false),
                         ('session_booked_late', 3, true, false), ('session_cancelled_late', 4, true, false),
                         ('session_below_minimum', 5, true, false), ('session_pass_ending', 6, false, true))
                 k(kind, ord, teaching, passes)
            left join public.session_notice_choices c
              on c.workspace_id = p_workspace_id and c.member_id = v_member and c.kind = k.kind
           where (not k.teaching or v_teaches) and (not k.passes or v_passes));
end;
$fn$;
revoke execute on function public.session_notice_choices_v1(uuid) from public, anon;
grant execute on function public.session_notice_choices_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1255);
