-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_save_core(p_me uuid, p_request uuid, p_meeting uuid, p_revision integer, p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_place text, p_link text, p_note text, p_guests uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
