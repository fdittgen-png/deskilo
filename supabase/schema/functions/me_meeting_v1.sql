-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_v1(p_meeting uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_meeting_caller();
  v_row public.me_meetings;
  v_mine boolean;
  v_answer text;
begin
  select * into v_row from public.me_meetings m where m.id = p_meeting;
  if found then
    v_mine := v_row.organiser = v_me;
    select g.answer into v_answer from public.me_meeting_guests g where g.meeting_id = v_row.id and g.user_id = v_me;
  end if;
  if v_row.id is null or not (v_mine or (v_answer is not null
                                          and not public.account_blocked_between(v_row.organiser, v_me))) then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object(
    'id', v_row.id, 'title', v_row.title, 'starts_at', v_row.starts_at, 'ends_at', v_row.ends_at,
    'place', v_row.place, 'link', v_row.link, 'note', v_row.note, 'cancelled', v_row.cancelled_at is not null, 'revision', v_row.revision,
    'mine', v_mine, 'organiser', public.me_meeting_name(v_row.organiser), 'answer', v_answer,
    'guests', case when v_mine then
        (select coalesce(jsonb_agg(jsonb_build_object('id', g.user_id, 'name', public.me_meeting_name(g.user_id),
                                                      'answer', g.answer) order by public.me_meeting_name(g.user_id)),
                         '[]'::jsonb)
           from public.me_meeting_guests g where g.meeting_id = v_row.id
            and public.account_field_visible_to(g.user_id, 'identity', v_me))
      else
        (select coalesce(jsonb_agg(jsonb_build_object('name', public.me_meeting_name(g.user_id))
                                   order by public.me_meeting_name(g.user_id)), '[]'::jsonb)
           from public.me_meeting_guests g
          where g.meeting_id = v_row.id and g.user_id <> v_me
            and public.account_field_visible_to(g.user_id, 'identity', v_me))
      end,
    'other_guests', case when v_mine then
        (select count(*) from public.me_meeting_guests g
          where g.meeting_id = v_row.id and not public.account_field_visible_to(g.user_id, 'identity', v_me)) else
        (select count(*) from public.me_meeting_guests g
          where g.meeting_id = v_row.id and g.user_id <> v_me
            and not public.account_field_visible_to(g.user_id, 'identity', v_me)) end);
end;
$function$
