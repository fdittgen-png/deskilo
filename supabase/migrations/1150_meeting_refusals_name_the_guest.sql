-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a refused guest is named in the refusal's detail, the invitation cap has its own reason; a link is an address)
--
-- #4806 -- a guest the organiser may not invite is named in the refusal (detail: reason and guest), so the app marks
-- that guest; the 20 open invitations of one organiser to one guest have their own reason, as removing the guest is
-- not what helps. #4807 -- a meeting's link is an https address with a host and no space, as the app checks it.

-- restates 1134: 3 of 81 lines change
CREATE OR REPLACE FUNCTION public.me_meeting_save_v1(p_meeting uuid, p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_place text, p_link text, p_note text, p_guests uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_me uuid := public.me_meeting_caller();
  v_row public.me_meetings;
  v_guests uuid[] := coalesce((select array_agg(distinct g) from unnest(p_guests) g where g is not null), '{}');
  v_new uuid;
begin
  if char_length(btrim(coalesce(p_title, ''))) not between 1 and 200
     or p_starts_at is null or p_ends_at is null or p_ends_at <= p_starts_at
     or p_ends_at - p_starts_at > make_interval(days => 7)
     or char_length(coalesce(p_place, '')) > 200 or char_length(coalesce(p_note, '')) > 2000
     or (coalesce(p_link, '') <> '' and (p_link !~ '^https://[^[:space:]/?#@]+([/?#][^[:space:]]*)?$' or char_length(p_link) > 500))
     or cardinality(v_guests) > 50 then
    raise exception 'a meeting has a title, ends after it starts within a week, and at most 50 guests'
      using errcode = 'DKN02', detail = 'meeting_fields';
  end if;
  -- one save of an organiser at a time: the counts below hold against parallel saves
  perform pg_advisory_xact_lock(hashtextextended('me_meeting:' || v_me::text, 0));
  if p_meeting is not null then
    select * into v_row from public.me_meetings m
     where m.id = p_meeting and m.organiser = v_me and m.cancelled_at is null for update;
    if not found then
      raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
    end if;
  end if;
  -- a meeting is set from now on, and ends after now: a new one, and a moved one (one left at its times keeps them,
  -- even once past)
  if (p_meeting is null or p_starts_at <> v_row.starts_at or p_ends_at <> v_row.ends_at)
     and (p_starts_at < now() - make_interval(hours => 1) or p_ends_at <= now()) then
    raise exception 'a meeting starts from now on' using errcode = 'DKN02', detail = 'meeting_past';
  end if;
  -- at most 200 to come, those called off among them until they end: counted for a new meeting and for one that
  -- ended and is set again
  if (p_meeting is null or v_row.ends_at <= now())
     and (select count(*) from public.me_meetings m
           where m.organiser = v_me and m.ends_at > now()) >= 200 then
    raise exception 'at most 200 meetings to come' using errcode = 'DKN02', detail = 'meeting_count';
  end if;
  -- every guest, new or kept, is asked again: someone who since stopped allowing it leaves the meeting unannounced; a
  -- new one who does not allow it is refused, in the same words as someone who does not exist
  v_guests := coalesce((select array_agg(g) from unnest(v_guests) g
                         where public.me_meeting_may_invite(v_me, g)
                            or not exists (select 1 from public.me_meeting_guests k
                                            where k.meeting_id = p_meeting and k.user_id = g)), '{}');
  foreach v_new in array v_guests loop
    if not public.me_meeting_may_invite(v_me, v_new) then
      raise exception 'this person cannot be invited' using errcode = 'DKN03', detail = json_build_object('reason', 'guest_unavailable', 'guest', v_new)::text;
    end if;
    -- a guest holds at most 20 open invitations from one organiser, those called off among them until they end
    if (select count(*) from public.me_meeting_guests k join public.me_meetings m on m.id = k.meeting_id
         where k.user_id = v_new and m.organiser = v_me and k.answer = 'pending'
           and m.ends_at > now() and m.id is distinct from p_meeting) >= 20 then
      raise exception 'this person cannot be invited' using errcode = 'DKN03', detail = json_build_object('reason', 'guest_invitations_cap', 'guest', v_new)::text;
    end if;
  end loop;
  if p_meeting is null then
    insert into public.me_meetings (organiser, title, starts_at, ends_at, place, link, note)
    values (v_me, btrim(p_title), p_starts_at, p_ends_at, coalesce(p_place, ''), coalesce(p_link, ''),
            coalesce(p_note, ''))
    returning * into v_row;
  else
    update public.me_meetings m
       set title = btrim(p_title), starts_at = p_starts_at, ends_at = p_ends_at, place = coalesce(p_place, ''),
           link = coalesce(p_link, ''), note = coalesce(p_note, '')
     where m.id = v_row.id;
    if (v_row.starts_at, v_row.ends_at) is distinct from (p_starts_at, p_ends_at) then
      update public.me_meeting_guests g set answer = 'pending', answered_at = null where g.meeting_id = v_row.id;
    end if;
    delete from public.me_meeting_guests g where g.meeting_id = v_row.id and g.user_id <> all (v_guests);
  end if;
  insert into public.me_meeting_guests (meeting_id, user_id)
  select v_row.id, g from unnest(v_guests) g
  on conflict (meeting_id, user_id) do nothing;
  return jsonb_build_object('id', v_row.id);
end;
$fn$;
revoke execute on function public.me_meeting_save_v1(uuid, text, timestamptz, timestamptz, text, text, text, uuid[])
  from public, anon;
grant execute on function public.me_meeting_save_v1(uuid, text, timestamptz, timestamptz, text, text, text, uuid[])
  to authenticated;

select public.set_deskilo_schema_version(1150);
