-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_engagement_set_v1(p_workspace_id uuid, p_session_id uuid, p_engagement_id uuid, p_expected_revision integer DEFAULT NULL::integer)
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
  update public.sessions set engagement_id = p_engagement_id, revision = revision + 1
   where id = v_s.id returning * into v_s;
  return jsonb_build_object('session_id', v_s.id, 'engagement_id', v_s.engagement_id, 'revision', v_s.revision);
end;
$function$
