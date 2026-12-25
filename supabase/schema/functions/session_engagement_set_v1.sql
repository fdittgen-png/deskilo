-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_engagement_set_v1(p_workspace_id uuid, p_session_id uuid, p_engagement_id uuid, p_expected_revision integer DEFAULT NULL::integer, p_practitioner_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    'only whoever manages the services chooses a session''s engagement');
  if p_engagement_id is null then
    raise exception 'a session is given under an engagement' using errcode = 'DKO01', detail = 'engagement_not_in_force';
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null then
    raise exception 'not a session of this business' using errcode = 'DKO01', detail = 'session_unknown';
  end if;
  if p_expected_revision is not null and v_s.revision <> p_expected_revision then
    raise exception 'the session changed since it was read' using errcode = 'DKO05', detail = 'session_changed';
  end if;
  if coalesce(p_practitioner_id, v_s.practitioner_id) = v_s.practitioner_id then
    update public.sessions set engagement_id = p_engagement_id, revision = revision + 1
     where id = v_s.id returning * into v_s;
  else
    update public.session_leaders set engagement_id = p_engagement_id
     where session_id = v_s.id and practitioner_id = p_practitioner_id and role = 'teacher';
    if not found then
      perform public.refuse('DKO01', '{"reason": "leader_unknown"}'::jsonb, 'this person does not teach this session');
    end if;
    update public.sessions set revision = revision + 1 where id = v_s.id returning * into v_s;
  end if;
  -- chosen by a person, it is for the room the session stands in; the rooms of the activity are not asked again
  if v_s.room_id is not null and not public.session_engagement_takes_room(p_engagement_id, v_s.room_id) then
    raise exception 'the room is not one of the practitioner''s engagement' using errcode = 'DKO02', detail = 'room_engagement';
  end if;
  return jsonb_build_object('session_id', v_s.id, 'engagement_id', p_engagement_id, 'revision', v_s.revision,
                            'practitioner_id', coalesce(p_practitioner_id, v_s.practitioner_id));
end;
$function$
