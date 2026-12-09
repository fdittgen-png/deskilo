-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table nobody reads directly; the calendar reader split so the feed reads the same dates; four new functions)
--
-- #4735 M2 -- the person's calendar in the calendar they already keep (Outlook, Apple Calendar, any iCalendar client).
--   * `me_calendar_page(p_me, ...)` is the reader of 1130 (events under their reading rule, event_readable_by), unchanged, for a person named by the caller. Only the
--     functions of this file call it: `me_calendar_v1` for the person signed in, the feed for the person whose address
--     it is.
--   * `me_calendar_feeds`: one subscription address per person, kept as the SHA-256 of its secret only, with what it
--     shows: `busy` (the default: the times the person is taken, each called by the word they chose) or `full` (each
--     date's title and business). The secret is shown once, when it is made.
--   * `me_calendar_feed_v1()` says whether the person has an address and what it shows;
--     `me_calendar_feed_rotate_v1(p_detail, p_busy_label)` makes a new address (the old one stops answering);
--     `me_calendar_feed_set_v1(p_detail, p_busy_label)` changes what it shows; `me_calendar_feed_revoke_v1()` removes it.
--     None of them is open to an assistant acting for the person.
--   * `me_calendar_feed_read_v1(p_token)`, for the function that serves the feed alone: the dates of the period around
--     today for the address's person, as the address shows them, or null for an address that does not exist.

create or replace function public.me_calendar_page(p_me uuid, p_from timestamptz, p_to timestamptz,
                                                   p_after_at timestamptz default null, p_after_key text default null,
                                                   p_limit integer default 200)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_items jsonb;
  v_count integer;
  v_last jsonb;
begin
  with mine as (
    select m.id, m.workspace_id from public.members m
     where m.user_id = p_me and m.status = 'active' and not m.is_kiosk
  ),
  received as (
    select distinct g.workspace_id, g.financial_subject_id from public.billing_access_grants g
     where g.principal_user_id = p_me and g.accepted_at is not null and g.revoked_at is null
       and not exists (select 1 from mine where mine.workspace_id = g.workspace_id)
  ),
  items as (
    select 'booking'::text as kind, r.id, r.workspace_id, true as member, r.starts_at as at, r.ends_at as until,
           coalesce(r.space_label, '') as title, r.status as state, null::integer as amount_minor, null::text as currency,
           null::text as number
      from public.reservations r join mine on mine.id = r.member_id
     where r.status <> 'cancelled' and r.starts_at < p_to and r.ends_at > p_from
    union all
    select 'class', b.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.session_bookings b join mine on mine.id = b.member_id
      join public.sessions s on s.id = b.session_id
      left join public.services sv on sv.id = s.service_id
     where b.state <> 'cancelled' and s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'teaching', s.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), s.state, null, null, null
      from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
      join mine on mine.id = p.member_id
      left join public.services sv on sv.id = s.service_id
     where s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'request', e.id, e.workspace_id, true, e.created_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status = 'pending' and e.created_at >= p_from and e.created_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'decision', e.id, e.workspace_id, true, e.decided_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status <> 'pending' and e.decided_at >= p_from and e.decided_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'invoice', i.id, i.workspace_id, false, i.issued_at, null, i.title, 'issued', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and i.number <> '' and i.issued_at >= p_from and i.issued_at < p_to
    union all
    select 'invoice_due', i.id, i.workspace_id, false, (i.due_on::timestamp at time zone w.timezone), null, i.title,
           'due', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
     where i.voided_at is null and i.number <> '' and i.due_on is not null
       and (i.due_on::timestamp at time zone w.timezone) >= p_from and (i.due_on::timestamp at time zone w.timezone) < p_to
    union all
    select 'reminder', rm.id, i.workspace_id, false, rm.sent_at, null, i.title, 'level ' || rm.level, null, null, i.number
      from public.invoice_reminders rm join public.invoices i on i.id = rm.invoice_id
      join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and rm.sent_at >= p_from and rm.sent_at < p_to
  ),
  page as (
    select it.*, it.kind || ':' || it.id::text as key from items it
     where p_after_at is null or (it.at, it.kind || ':' || it.id::text) > (p_after_at, coalesce(p_after_key, ''))
     order by it.at, it.kind || ':' || it.id::text
     limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'business_id', p.workspace_id, 'business', w.name, 'member', p.member,
           'at', p.at, 'until', p.until, 'title', p.title, 'state', p.state, 'amount_minor', p.amount_minor,
           'currency', p.currency, 'number', p.number, 'key', p.key,
           'day', (p.at at time zone w.timezone)::date) order by p.at, p.key), '[]'::jsonb),
         count(*)
    into v_items, v_count
    from page p join public.workspaces w on w.id = p.workspace_id;

  if v_count > v_limit then
    v_items := v_items - v_limit;
    v_last := v_items -> (v_limit - 1);
    return jsonb_build_object('items', v_items,
                              'next', jsonb_build_object('at', v_last ->> 'at', 'key', v_last ->> 'key'));
  end if;
  return jsonb_build_object('items', v_items, 'next', null);
end;
$fn$;

revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer)
  from public, anon, authenticated;

-- restates 1130
create or replace function public.me_calendar_v1(p_from timestamptz, p_to timestamptz, p_after_at timestamptz default null,
                                                 p_after_key text default null, p_limit integer default 200)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'sign in to read your calendar' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s calendar' using errcode = 'DKN01', detail = 'assistant';
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 366) then
    raise exception 'a calendar period ends after it starts and spans at most 366 days' using errcode = 'DKN02',
      detail = 'calendar_period';
  end if;
  return public.me_calendar_page(v_me, p_from, p_to, p_after_at, p_after_key, p_limit);
end;
$fn$;

revoke execute on function public.me_calendar_v1(timestamptz, timestamptz, timestamptz, text, integer) from public, anon;
grant execute on function public.me_calendar_v1(timestamptz, timestamptz, timestamptz, text, integer) to authenticated;

-- ── the addresses: one per person, its secret kept only as its hash
create table if not exists public.me_calendar_feeds (
  user_id uuid primary key references auth.users (id) on delete cascade,
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  detail text not null default 'busy' check (detail in ('busy', 'full')),
  busy_label text not null default 'Busy' check (char_length(btrim(busy_label)) between 1 and 40),
  made_at timestamptz not null default now()
);
select public.ensure_system_columns('me_calendar_feeds');
select public.ensure_table_guards('public.me_calendar_feeds', null, null);

-- The caller, signed in and acting for themself (never an assistant), or a refusal.
create or replace function public.me_calendar_feed_caller()
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'sign in to manage your calendar address' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not manage the person''s calendar address' using errcode = 'DKN01',
      detail = 'assistant';
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.me_calendar_feed_caller() from public, anon, authenticated;

create or replace function public.me_calendar_feed_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_calendar_feed_caller();
  v_row public.me_calendar_feeds;
begin
  select * into v_row from public.me_calendar_feeds f where f.user_id = v_me;
  if not found then
    return jsonb_build_object('active', false);
  end if;
  return jsonb_build_object('active', true, 'detail', v_row.detail, 'busy_label', v_row.busy_label,
                            'made_at', v_row.made_at);
end;
$fn$;
revoke execute on function public.me_calendar_feed_v1() from public, anon;
grant execute on function public.me_calendar_feed_v1() to authenticated;

create or replace function public.me_calendar_feed_rotate_v1(p_detail text default null, p_busy_label text default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_calendar_feed_caller();
  v_token text := encode(extensions.gen_random_bytes(32), 'hex');
  v_row public.me_calendar_feeds;
begin
  if p_detail is not null and p_detail not in ('busy', 'full') then
    raise exception 'a calendar address shows the busy times or the full dates' using errcode = 'DKN02',
      detail = 'feed_detail';
  end if;
  if p_busy_label is not null and char_length(btrim(p_busy_label)) not between 1 and 40 then
    raise exception 'the word for a busy time has 1 to 40 characters' using errcode = 'DKN02', detail = 'feed_label';
  end if;
  insert into public.me_calendar_feeds as f (user_id, token_hash, detail, busy_label, made_at)
  values (v_me, encode(extensions.digest(v_token, 'sha256'), 'hex'), coalesce(p_detail, 'busy'),
          coalesce(btrim(p_busy_label), 'Busy'), now())
  on conflict (user_id) do update
    set token_hash = excluded.token_hash,
        detail = coalesce(p_detail, f.detail),
        busy_label = coalesce(btrim(p_busy_label), f.busy_label),
        made_at = now()
  returning * into v_row;
  return jsonb_build_object('active', true, 'token', v_token, 'detail', v_row.detail, 'busy_label', v_row.busy_label,
                            'made_at', v_row.made_at);
end;
$fn$;
revoke execute on function public.me_calendar_feed_rotate_v1(text, text) from public, anon;
grant execute on function public.me_calendar_feed_rotate_v1(text, text) to authenticated;

create or replace function public.me_calendar_feed_set_v1(p_detail text, p_busy_label text default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_calendar_feed_caller();
begin
  if p_detail is null or p_detail not in ('busy', 'full') then
    raise exception 'a calendar address shows the busy times or the full dates' using errcode = 'DKN02',
      detail = 'feed_detail';
  end if;
  if p_busy_label is not null and char_length(btrim(p_busy_label)) not between 1 and 40 then
    raise exception 'the word for a busy time has 1 to 40 characters' using errcode = 'DKN02', detail = 'feed_label';
  end if;
  update public.me_calendar_feeds f
     set detail = p_detail, busy_label = coalesce(btrim(p_busy_label), f.busy_label)
   where f.user_id = v_me;
  return public.me_calendar_feed_v1();
end;
$fn$;
revoke execute on function public.me_calendar_feed_set_v1(text, text) from public, anon;
grant execute on function public.me_calendar_feed_set_v1(text, text) to authenticated;

create or replace function public.me_calendar_feed_revoke_v1()
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_calendar_feed_caller();
begin
  delete from public.me_calendar_feeds f where f.user_id = v_me;
  return jsonb_build_object('active', false);
end;
$fn$;
revoke execute on function public.me_calendar_feed_revoke_v1() from public, anon;
grant execute on function public.me_calendar_feed_revoke_v1() to authenticated;

-- ── what the address serves: two months back, ten months ahead, at most 2000 dates
create or replace function public.me_calendar_feed_read_v1(p_token text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_row public.me_calendar_feeds;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => 60);
  v_to timestamptz := date_trunc('day', now()) + make_interval(days => 300);
  v_page jsonb;
  v_after_at timestamptz;
  v_after_key text;
  v_items jsonb := '[]'::jsonb;
  v_out jsonb := '[]'::jsonb;
  v_item jsonb;
  v_n integer := 0;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  select * into v_row from public.me_calendar_feeds f
   where f.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if not found then
    return null;
  end if;
  loop
    v_page := public.me_calendar_page(v_row.user_id, v_from, v_to, v_after_at, v_after_key, 500);
    v_items := v_items || coalesce(v_page -> 'items', '[]'::jsonb);
    v_n := v_n + 1;
    exit when v_page -> 'next' is null or jsonb_typeof(v_page -> 'next') = 'null' or v_n >= 4;
    v_after_at := (v_page -> 'next' ->> 'at')::timestamptz;
    v_after_key := v_page -> 'next' ->> 'key';
  end loop;
  for v_item in select value from jsonb_array_elements(v_items) loop
    if v_row.detail = 'busy' then
      -- busy: only what takes the person's time, with no word of what or where
      continue when v_item ->> 'until' is null;
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'title', v_row.busy_label);
    else
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'day', v_item -> 'day',
        'title', case when coalesce(v_item ->> 'title', '') = '' then v_item ->> 'kind' else v_item ->> 'title' end,
        'kind', v_item -> 'kind', 'business', v_item -> 'business', 'number', v_item -> 'number');
    end if;
  end loop;
  return jsonb_build_object('detail', v_row.detail, 'items', v_out);
end;
$fn$;
revoke execute on function public.me_calendar_feed_read_v1(text) from public, anon, authenticated;
grant execute on function public.me_calendar_feed_read_v1(text) to service_role;

select public.set_deskilo_schema_version(1132);
