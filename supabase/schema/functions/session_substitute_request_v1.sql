-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_substitute_request_v1(p_workspace_id uuid, p_session_id uuid, p_request_id uuid, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me uuid;
  v_s public.sessions;
  v_note text := btrim(coalesce(p_note, ''));
  v_event uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  select s.* into v_s from public.sessions s
    join public.session_leaders l on l.session_id = s.id
    join public.session_practitioners p on p.id = l.practitioner_id
   where s.workspace_id = p_workspace_id and s.id = p_session_id and p.member_id = v_me;
  -- anyone else is told there is no such session
  if v_me is null or v_s.id is null or p_request_id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  if char_length(v_note) > 2000 then
    perform public.refuse('DKO14', '{"reason": "note"}'::jsonb, 'the note is longer than 2000 characters');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'substitute',
    md5(concat_ws('|', auth.uid(), p_session_id, v_note)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_s from public.sessions s where s.id = v_s.id for update;
  if v_s.state <> 'scheduled' then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_scheduled', 'state', v_s.state),
      'this session is no longer planned');
  end if;
  if v_s.starts_at <= public.business_now(p_workspace_id) then
    perform public.refuse('DKO14', '{"reason": "started"}'::jsonb, 'this session has already started');
  end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'session_substitute', 'submitted', v_me, v_me,
          jsonb_build_object('session_id', v_s.id,
                             'service', coalesce((select v.name from public.services v
                                                   where v.workspace_id = p_workspace_id and v.id = v_s.service_id), ''),
                             'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'note', v_note,
                             'request_id', p_request_id),
          'pending')
  on conflict ((payload ->> 'session_id'), subject_member_id) where type = 'session_substitute' and status = 'pending' do nothing
  returning id into v_event;
  if v_event is null then
    perform public.refuse('DKO14', '{"reason": "asked"}'::jsonb, 'a substitute is already asked for this session');
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('session_id', v_s.id,
    'pending', true, 'event_id', v_event, 'replayed', false));
end;
$function$
