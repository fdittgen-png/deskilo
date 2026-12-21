-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_mode_set_v1(p_workspace_id uuid, p_session_id uuid, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
begin
  if not public.feature_effective(p_workspace_id, 'sessionRequests') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'not allowed to change how this session is joined');
  end if;
  if p_mode is not null and p_mode not in ('direct', 'request') then
    perform public.refuse('DKO01', '{"reason": "join_mode"}'::jsonb, 'a session is joined directly or on request');
  end if;
  update public.sessions set join_mode = p_mode
   where workspace_id = p_workspace_id and id = p_session_id
  returning * into v_s;
  if v_s.id is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'no such session');
  end if;
  return jsonb_build_object('session_id', v_s.id, 'join_mode', v_s.join_mode, 'effective', public.session_join_mode(v_s));
end;
$function$
