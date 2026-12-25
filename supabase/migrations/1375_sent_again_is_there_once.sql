-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four columns on me_meetings and one on each of two message tables; new functions beside the released ones, which keep their
--  names, arguments, answers and words; the calendar address leaves out dates that are not sure)
-- audience: all row readers (no role of the app reads me_meetings, account_messages or account_group_messages itself)
--
-- A meeting or a message sent again after a lost answer is there once, and what is not sure takes nobody's time.
--
--   * me_meeting_save_v2 names its request and the revision it was made from. The same save again answers what it answered; a text
--     corrected after a lost answer is a change of the same meeting; a save from an older revision is refused with DK409.
--     me_meeting_save_v1 calls the same core.
--   * me_meeting_cancel_v1: calling off what is called off is answered, not refused.
--   * send_account_message_v2 and send_account_group_message_v2 name their request, as send_conversation_message_v2 does. The same
--     request with another text is refused with DKG07: it would be taken for sent.
--   * me_takes_time says once what makes a person busy. The calendar address reads it, and reads twenty pages instead of four.
--   * me_meeting_invitable_v1 looks for the letters as typed.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ===== meetings =====
alter table public.me_meetings
  add column request_id uuid,                          -- the request that made the meeting: sent again, it finds it
  add column revision integer not null default 1,
  add column last_request uuid,                        -- the request of the save that stands
  add column left_out uuid[] not null default '{}';    -- the guests that save left out, for the same answer again
create unique index me_meetings_request on public.me_meetings (organiser, request_id) where request_id is not null;

-- Everything me_meeting_save_v1 decides, for the person p_me. What is new is marked with -->
create function public.me_meeting_save_core(p_me uuid, p_request uuid, p_meeting uuid, p_revision integer, p_title text,
  p_starts_at timestamptz, p_ends_at timestamptz, p_place text, p_link text, p_note text, p_guests uuid[])
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_row public.me_meetings;
  v_meeting uuid := p_meeting;
  v_again boolean := false;
  v_left_out uuid[] := '{}';
  v_asked uuid[] := coalesce((select array_agg(distinct g order by g) from unnest(p_guests) g where g is not null), '{}');
  v_guests uuid[];
  v_new uuid;
begin
  if char_length(btrim(coalesce(p_title, ''))) not between 1 and 200
     or p_starts_at is null or p_ends_at is null or p_ends_at <= p_starts_at
     or p_ends_at - p_starts_at > make_interval(days => 7)
     or char_length(coalesce(p_place, '')) > 200 or char_length(coalesce(p_note, '')) > 2000
     or (coalesce(p_link, '') <> '' and (p_link !~ '^https://[^[:space:]/?#@]+([/?#][^[:space:]]*)?$' or char_length(p_link) > 500))
     or cardinality(v_asked) > 50 then
    raise exception 'a meeting has a title, ends after it starts within a week, and at most 50 guests'
      using errcode = 'DKN02', detail = 'meeting_fields';
  end if;
  if p_request is null then --> a save names its request
    raise exception 'a save names its request' using errcode = 'DKN02', detail = 'request_id';
  end if;
  -- one save of an organiser at a time: the counts below hold against parallel saves
  perform pg_advisory_xact_lock(hashtextextended('me_meeting:' || p_me::text, 0));
  if v_meeting is null then
    --> the answer to this request was lost: the meeting stands
    select m.id into v_meeting from public.me_meetings m where m.organiser = p_me and m.request_id = p_request;
  end if;
  if v_meeting is not null then
    select * into v_row from public.me_meetings m
     where m.id = v_meeting and m.organiser = p_me and m.cancelled_at is null for update;
    if not found then
      raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
    end if;
    --> the save that stands came from this very form: whom it left out is left out still
    v_again := v_row.last_request is not distinct from p_request;
    v_left_out := case when v_again then v_row.left_out else '{}' end;
    --> it already stands as asked: answered again, nobody is told twice
    if (v_row.title, v_row.starts_at, v_row.ends_at, v_row.place, v_row.link, v_row.note)
         = (btrim(p_title), p_starts_at, p_ends_at, coalesce(p_place, ''), coalesce(p_link, ''), coalesce(p_note, ''))
       and v_asked = coalesce((select array_agg(x.id order by x.id)
                                 from (select g.user_id from public.me_meeting_guests g where g.meeting_id = v_row.id
                                       union select unnest(v_left_out)) x(id)), '{}')
       and (v_again or not exists (select 1 from unnest(v_asked) g where not public.me_meeting_may_invite(p_me, g))) then
      return jsonb_build_object('id', v_row.id, 'revision', v_row.revision, 'dropped', to_jsonb(v_left_out));
    end if;
    --> somebody else, or another device, saved it since this form was opened. After a lost answer the form's own save is not that
    if not v_again and p_revision is distinct from v_row.revision then
      raise exception 'the meeting was changed meanwhile' using errcode = 'DK409',
        detail = json_build_object('reason', 'changed_meanwhile', 'revision', v_row.revision)::text;
    end if;
  end if;
  if (v_meeting is null or p_starts_at <> v_row.starts_at or p_ends_at <> v_row.ends_at)
     and (p_starts_at < now() - make_interval(hours => 1) or p_ends_at <= now()) then
    raise exception 'a meeting starts from now on' using errcode = 'DKN02', detail = 'meeting_past';
  end if;
  if (v_meeting is null or v_row.ends_at <= now())
     and (select count(*) from public.me_meetings m where m.organiser = p_me and m.ends_at > now()) >= 200 then
    raise exception 'at most 200 meetings to come' using errcode = 'DKN02', detail = 'meeting_count';
  end if;
  v_guests := coalesce((select array_agg(g) from unnest(v_asked) g
                         where public.me_meeting_may_invite(p_me, g)
                            or not (g = any (v_left_out)
                                    or exists (select 1 from public.me_meeting_guests k where k.meeting_id = v_meeting and k.user_id = g))), '{}');
  foreach v_new in array v_guests loop
    if not public.me_meeting_may_invite(p_me, v_new) then
      raise exception 'this person cannot be invited' using errcode = 'DKN03', detail = json_build_object('reason', 'guest_unavailable', 'guest', v_new)::text;
    end if;
    if (select count(*) from public.me_meeting_guests k join public.me_meetings m on m.id = k.meeting_id
         where k.user_id = v_new and m.organiser = p_me and k.answer = 'pending'
           and m.ends_at > now() and m.id is distinct from v_meeting) >= 20 then
      raise exception 'this person cannot be invited' using errcode = 'DKN03', detail = json_build_object('reason', 'guest_invitations_cap', 'guest', v_new)::text;
    end if;
  end loop;
  if v_meeting is null then
    insert into public.me_meetings (organiser, title, starts_at, ends_at, place, link, note, request_id, last_request)
    values (p_me, btrim(p_title), p_starts_at, p_ends_at, coalesce(p_place, ''), coalesce(p_link, ''), coalesce(p_note, ''), p_request, p_request)
    returning * into v_row;
  else
    if (v_row.starts_at, v_row.ends_at) is distinct from (p_starts_at, p_ends_at) then
      update public.me_meeting_guests g set answer = 'pending', answered_at = null where g.meeting_id = v_row.id;
    end if;
    update public.me_meetings m
       set title = btrim(p_title), starts_at = p_starts_at, ends_at = p_ends_at, place = coalesce(p_place, ''),
           link = coalesce(p_link, ''), note = coalesce(p_note, ''), revision = m.revision + 1, last_request = p_request,
           left_out = array(select g from unnest(v_asked) g where g <> all (v_guests))
     where m.id = v_row.id returning * into v_row;
    delete from public.me_meeting_guests g where g.meeting_id = v_row.id and g.user_id <> all (v_guests);
  end if;
  insert into public.me_meeting_guests (meeting_id, user_id)
  select v_row.id, g from unnest(v_guests) g
  on conflict (meeting_id, user_id) do nothing;
  return jsonb_build_object('id', v_row.id, 'revision', v_row.revision, 'dropped', to_jsonb(v_row.left_out));
end;
$function$;

create function public.me_meeting_save_v2(p_request uuid, p_meeting uuid, p_revision integer, p_title text, p_starts_at timestamptz,
  p_ends_at timestamptz, p_place text, p_link text, p_note text, p_guests uuid[])
returns jsonb language sql security definer set search_path to 'public' as $$
  select public.me_meeting_save_core(public.me_meeting_caller(), p_request, p_meeting, p_revision, p_title, p_starts_at, p_ends_at,
                                     p_place, p_link, p_note, p_guests)
$$;

create function public.me_meeting_cancel_core(p_me uuid, p_meeting uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
begin
  -- called off already, by this person: said again, not refused
  update public.me_meetings m
     set cancelled_at = coalesce(m.cancelled_at, now()), revision = m.revision + (m.cancelled_at is null)::integer
   where m.id = p_meeting and m.organiser = p_me;
  if not found then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object('id', p_meeting, 'cancelled', true);
end;
$function$;
-- restates 1134
create or replace function public.me_meeting_cancel_v1(p_meeting uuid)
returns jsonb language sql security definer set search_path to 'public' as $$
  select public.me_meeting_cancel_core(public.me_meeting_caller(), p_meeting)
$$;

-- the released save, for apps that name no request: the same rules, one meeting for each call as before
-- restates 1150
create or replace function public.me_meeting_save_v1(p_meeting uuid, p_title text, p_starts_at timestamptz, p_ends_at timestamptz,
  p_place text, p_link text, p_note text, p_guests uuid[])
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_me uuid := public.me_meeting_caller();
begin
  -- before the revision is read: another save of this person that is still running would leave it behind
  perform pg_advisory_xact_lock(hashtextextended('me_meeting:' || v_me::text, 0));
  return jsonb_build_object('id', public.me_meeting_save_core(v_me, gen_random_uuid(), p_meeting,
    (select m.revision from public.me_meetings m where m.id = p_meeting and m.organiser = v_me),
    p_title, p_starts_at, p_ends_at, p_place, p_link, p_note, p_guests) -> 'id');
end;
$$;

-- me_meeting_v1 also says the revision a change is made from; all else as released
do $patch$
declare
  v text;
begin
  v := pg_temp.anchor_replace(pg_get_functiondef('public.me_meeting_v1(uuid)'::regprocedure),
    $a$'cancelled', v_row.cancelled_at is not null,$a$,
    $b$'cancelled', v_row.cancelled_at is not null, 'revision', v_row.revision,$b$);
  if v is null then raise exception 'me_meeting_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;
end
$patch$;

-- a name is looked for as it is typed: % and _ are letters, not patterns
do $patch$
declare
  v text;
begin
  v := pg_temp.anchor_replace(pg_get_functiondef('public.me_meeting_invitable_v1(text)'::regprocedure),
    $a$and public.me_meeting_name(b.user_id) ilike '%' || coalesce(btrim(p_query), '') || '%'$a$,
    $b$and strpos(lower(public.me_meeting_name(b.user_id)), lower(coalesce(btrim(p_query), ''))) > 0$b$);
  if v is null then raise exception 'me_meeting_invitable_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;
end
$patch$;

-- ===== the calendar address =====
-- The calendar shows everything in the project books a person may read. Their own work is what they entered themselves, time and
-- appointments: not what a colleague or a supplier did, not a sale, not the first or the last day of a project.
create function public.me_own_work(p_me uuid, p_key text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.project_entries e
                  where e.id = case when p_key ~ '^project:[0-9a-f-]{36}$' then substr(p_key, 9)::uuid end
                    and e.kind in ('Time', 'Event') and e.supplier is null and e.created_by_user = p_me)
$$;
-- What takes a person's time, for every reader that says "busy": the calendar address, and later free and busy for connected apps.
-- p_item is an entry of me_calendar_page
create function public.me_takes_time(p_me uuid, p_item jsonb)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select case p_item ->> 'kind'
    when 'booking' then p_item ->> 'state' in ('reserved', 'checked_in', 'completed')
    when 'class' then p_item ->> 'state' in ('booked', 'held', 'attended')
    when 'teaching' then public.session_state_occupies(p_item ->> 'state')
    when 'meeting' then p_item ->> 'state' in ('organiser', 'accepted')
    when 'project' then public.me_own_work(p_me, p_item ->> 'key')
    else false end
$$;

-- restates 1335
create or replace function public.me_calendar_feed_read_v1(p_token text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_row public.me_calendar_feeds;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => 60);
  v_to timestamptz := date_trunc('day', now()) + make_interval(days => 300);
  v_page jsonb;
  v_next jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  select * into v_row from public.me_calendar_feeds f
   where f.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if not found then
    return null;
  end if;
  -- 20 pages of 500: 10,000 dates in 360 days, 27 a day. The nearest dates come first, so what is beyond is the farthest away.
  for v_n in 1..20 loop
    v_page := public.me_calendar_page(v_row.user_id, v_from, v_to, (v_next ->> 'at')::timestamptz, v_next ->> 'key', 500);
    v_out := v_out || coalesce((
      select jsonb_agg(case when v_row.detail = 'busy' then
          jsonb_build_object('uid', x.uid, 'start', x.i -> 'at', 'end', x.i -> 'until', 'title', v_row.busy_label)
        else
          jsonb_build_object('uid', x.uid, 'start', x.i -> 'at', 'end', x.i -> 'until', 'day', x.i -> 'day', 'all_day', x.i -> 'all_day',
            'title', case when coalesce(x.i ->> 'title', '') = '' then x.i ->> 'kind' else x.i ->> 'title' end,
            'kind', x.i -> 'kind', 'business', x.i -> 'business', 'number', x.i -> 'number')
        end order by x.n)
        from (select e.i, e.n, encode(extensions.digest('deskilo-me|' || (e.i ->> 'key'), 'sha256'), 'hex') || '@deskilo.app' as uid
                from jsonb_array_elements(v_page -> 'items') with ordinality e(i, n)) x
       where case
         -- busy: only what takes the person's time, with no word of what or where; a day without an hour takes none
         when v_row.detail = 'busy' then x.i ->> 'until' is not null and public.me_takes_time(v_row.user_id, x.i)
         -- a date that is not sure stays out: an unanswered or called-off meeting, a place on a waiting list, an appointment that ran out
         when x.i ->> 'kind' in ('meeting', 'class', 'teaching') then public.me_takes_time(v_row.user_id, x.i)
         else true end), '[]'::jsonb);
    v_next := v_page -> 'next';
    exit when coalesce(jsonb_typeof(v_next), 'null') = 'null';
  end loop;
  return jsonb_build_object('detail', v_row.detail, 'items', v_out);
end;
$function$;

-- ===== personal and group messages =====
-- a text edited since is still the message that was sent: only an unedited one is compared, and no trace of the first wording is kept
alter table public.account_messages add column request_id uuid;
create unique index account_messages_request on public.account_messages (author_id, request_id) where request_id is not null;
alter table public.account_group_messages add column request_id uuid;
create unique index account_group_messages_request on public.account_group_messages (author_id, request_id) where request_id is not null;

-- Everything send_account_message decides, for the person p_me. New: the request, and a code on every refusal.
create function public.account_message_send_core(p_me uuid, p_recipient uuid, p_body text, p_request uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_a uuid := least(p_me, p_recipient);
  v_b uuid := greatest(p_me, p_recipient);
  v_sent public.account_messages;
  v_id uuid;
  v_state text := 'accepted';
begin
  if p_request is null then
    raise exception 'request id required' using errcode = 'DKN02', detail = 'request_id';
  end if;
  if p_recipient is null or p_recipient = p_me or p_body is null or length(btrim(p_body)) not between 1 and 4000 then
    raise exception 'invalid message' using errcode = 'DKN02', detail = 'body';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_a::text || v_b::text, 1791));
  -- the same send again: its answer was lost, the message stands
  select * into v_sent from public.account_messages m where m.author_id = p_me and m.request_id = p_request;
  if v_sent.id is not null then
    if not exists (select 1 from public.account_conversations c where c.id = v_sent.conversation_id and c.user_a = v_a and c.user_b = v_b) then
      raise exception 'request id already used for another conversation' using errcode = 'DKG07';
    end if;
    if v_sent.edited_at is null and v_sent.body is distinct from btrim(p_body) then
      raise exception 'request id already used for another text' using errcode = 'DKG07';
    end if;
    return jsonb_build_object('conversation_id', v_sent.conversation_id, 'message_id', v_sent.id);
  end if;
  if public.account_blocked_between(p_me, p_recipient) then
    raise exception 'recipient unavailable' using errcode = 'DKN03', detail = 'recipient_unavailable';
  end if;
  select id into v_id from public.account_conversations where user_a = v_a and user_b = v_b;
  if v_id is null then
    if not public.account_field_visible_to(p_recipient, 'reachability', p_me) then
      if public.account_audience_of(p_recipient, 'reachability') = 'nobody' then
        raise exception 'recipient unavailable' using errcode = 'DKN03', detail = 'recipient_unavailable';
      end if;
      if (select count(*) from public.account_conversations c
           where c.requested_by = p_me and c.request_state <> 'accepted' and c.created_datetime > now() - make_interval(days => 1))
         >= (public.setting_value(null, 'messaging.message_requests_per_day') #>> '{}')::int then
        raise exception 'message limit reached' using errcode = 'DKN03', detail = 'message_limit';
      end if;
      v_state := 'pending';
    end if;
    insert into public.account_conversations (user_a, user_b, request_state, requested_by)
    values (v_a, v_b, v_state, case when v_state = 'pending' then p_me end) returning id into v_id;
  end if;
  if (select count(*) from public.account_messages where author_id = p_me and created_at > now() - make_interval(mins => 1)) >= 30 then
    raise exception 'message limit reached' using errcode = 'DKN03', detail = 'message_limit';
  end if;
  insert into public.account_messages (conversation_id, author_id, body, request_id)
  values (v_id, p_me, btrim(p_body), p_request) returning * into v_sent;
  update public.account_conversations set updated_at = now() where id = v_id;
  return jsonb_build_object('conversation_id', v_id, 'message_id', v_sent.id);
end;
$function$;

create function public.account_group_member_is(p_group uuid, p_user uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.account_group_members m where m.group_id = p_group and m.user_id = p_user and m.left_at is null)
$$;

create function public.account_group_message_send_core(p_me uuid, p_group uuid, p_body text, p_request uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_sent public.account_group_messages;
begin
  if p_request is null then
    raise exception 'request id required' using errcode = 'DKN02', detail = 'request_id';
  end if;
  if p_body is null or length(btrim(p_body)) not between 1 and 4000 then
    raise exception 'invalid message' using errcode = 'DKN02', detail = 'body';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('account_group_message:' || p_me::text, 0));
  if not public.account_group_member_is(p_group, p_me) then
    raise exception 'not in this group' using errcode = 'DKN01', detail = 'conversation';
  end if;
  select * into v_sent from public.account_group_messages m where m.author_id = p_me and m.request_id = p_request;
  if v_sent.id is not null then
    if v_sent.group_id <> p_group then
      raise exception 'request id already used for another conversation' using errcode = 'DKG07';
    end if;
    if v_sent.edited_at is null and v_sent.body is distinct from btrim(p_body) then
      raise exception 'request id already used for another text' using errcode = 'DKG07';
    end if;
    return jsonb_build_object('conversation_id', p_group, 'message_id', v_sent.id);
  end if;
  if (select count(*) from public.account_group_messages where author_id = p_me and created_at > now() - make_interval(mins => 1)) >= 30 then
    raise exception 'message limit reached' using errcode = 'DKN03', detail = 'message_limit';
  end if;
  insert into public.account_group_messages (group_id, author_id, body, request_id)
  values (p_group, p_me, btrim(p_body), p_request) returning * into v_sent;
  update public.account_groups set last_message_at = now() where id = p_group;
  return jsonb_build_object('conversation_id', p_group, 'message_id', v_sent.id);
end;
$function$;

create function public.send_account_message_v2(p_recipient uuid, p_body text, p_expected_account uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.mcp_require_native();
  if p_expected_account is distinct from auth.uid() then
    raise exception 'account changed' using errcode = 'DKN01', detail = 'account_changed';
  end if;
  return public.account_message_send_core(auth.uid(), p_recipient, p_body, p_request_id);
end;
$function$;
create function public.send_account_group_message_v2(p_group uuid, p_body text, p_expected_account uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.mcp_require_native();
  if p_expected_account is distinct from auth.uid() then
    raise exception 'account changed' using errcode = 'DKN01', detail = 'account_changed';
  end if;
  return public.account_group_message_send_core(auth.uid(), p_group, p_body, p_request_id);
end;
$function$;

-- the released sends, for apps that name no request: the same rules and the same words, one message for each call as before. What
-- was P0001 has its code now; the released app reads the words
-- restates 0388
create or replace function public.send_account_message(p_recipient uuid, p_body text, p_expected_account uuid)
returns uuid language sql security definer set search_path to 'public' as $$
  select (public.send_account_message_v2(p_recipient, p_body, p_expected_account, gen_random_uuid()) ->> 'conversation_id')::uuid
$$;
-- restates 0384
create or replace function public.send_account_group_message(p_group uuid, p_body text, p_expected_account uuid)
returns uuid language sql security definer set search_path to 'public' as $$
  select (public.send_account_group_message_v2(p_group, p_body, p_expected_account, gen_random_uuid()) ->> 'message_id')::uuid
$$;

-- ===== a booking that stands at a business the person left =====
-- Leaving keeps the bookings. They stay in the person's own list, and the person can call them off.
do $patch$
declare
  v text;
begin
  v := pg_temp.anchor_replace(pg_get_functiondef('public.cancel_reservation(uuid)'::regprocedure),
    $a$if v_res.id is null or not public.reservation_place_visible($a$,
    $b$if v_res.id is null or not exists (select 1 from public.members m where m.id = v_res.member_id and m.user_id = auth.uid())
     and not public.reservation_place_visible($b$);
  if v is null then raise exception 'cancel_reservation is not as expected' using errcode = 'P0001'; end if;
  execute v;
end
$patch$;

-- ===== who may call what =====
revoke execute on function public.me_meeting_save_core(uuid, uuid, uuid, integer, text, timestamptz, timestamptz, text, text, text, uuid[]) from public, anon, authenticated;
revoke execute on function public.me_meeting_cancel_core(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.me_own_work(uuid, text) from public, anon, authenticated;
revoke execute on function public.me_takes_time(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.account_message_send_core(uuid, uuid, text, uuid) from public, anon, authenticated;
revoke execute on function public.account_group_member_is(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.account_group_message_send_core(uuid, uuid, text, uuid) from public, anon, authenticated;
revoke execute on function public.me_meeting_save_v2(uuid, uuid, integer, text, timestamptz, timestamptz, text, text, text, uuid[]) from public, anon;
grant execute on function public.me_meeting_save_v2(uuid, uuid, integer, text, timestamptz, timestamptz, text, text, text, uuid[]) to authenticated;
revoke execute on function public.send_account_message_v2(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.send_account_message_v2(uuid, text, uuid, uuid) to authenticated;
revoke execute on function public.send_account_group_message_v2(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.send_account_group_message_v2(uuid, text, uuid, uuid) to authenticated;
-- the released ones keep theirs
revoke execute on function public.me_meeting_save_v1(uuid, text, timestamptz, timestamptz, text, text, text, uuid[]) from public, anon;
grant execute on function public.me_meeting_save_v1(uuid, text, timestamptz, timestamptz, text, text, text, uuid[]) to authenticated;
revoke execute on function public.me_meeting_cancel_v1(uuid) from public, anon;
grant execute on function public.me_meeting_cancel_v1(uuid) to authenticated;
revoke execute on function public.send_account_message(uuid, text, uuid) from public, anon;
grant execute on function public.send_account_message(uuid, text, uuid) to authenticated;
revoke execute on function public.send_account_group_message(uuid, text, uuid) from public, anon;
grant execute on function public.send_account_group_message(uuid, text, uuid) to authenticated;
revoke execute on function public.me_calendar_feed_read_v1(text) from public, anon, authenticated;
grant execute on function public.me_calendar_feed_read_v1(text) to service_role;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1375);
