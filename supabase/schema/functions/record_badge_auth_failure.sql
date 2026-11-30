-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_badge_auth_failure(p_hash text, p_workspace uuid, p_kiosk uuid DEFAULT NULL::uuid, p_tried_for uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_window int := (public.setting_value(null, 'security.badge_lockout_minutes') #>> '{}')::int;
  v_failures int := (public.setting_value(null, 'security.badge_lockout_failures') #>> '{}')::int;
  v_told uuid := coalesce(p_workspace, p_tried_for);
  v_count int;
  v_tell boolean;
begin
  insert into public.badge_auth_attempts (token_hash, succeeded, workspace_id, step, kiosk_workspace_id)
  values (p_hash, false, p_workspace, 'pin', p_kiosk);
  if v_told is null then return; end if;
  if p_workspace is not null then
    v_tell := public.badge_signin_paused(p_workspace);
    select count(*) into v_count from public.badge_auth_attempts
     where workspace_id = p_workspace and not succeeded and step = 'pin'
       and attempted_at > now() - make_interval(mins => v_window);
  else
    -- p_tried_for: a badge of that business tried where it is not signed
    -- in; counted in that place.
    select count(*) into v_count from public.badge_auth_attempts
     where token_hash = p_hash and not succeeded and step = 'pin'
       and kiosk_workspace_id is not distinct from p_kiosk
       and attempted_at > now() - make_interval(mins => v_window);
    v_tell := v_count >= v_failures;
  end if;
  if v_tell and not exists (
    select 1 from public.events where workspace_id = v_told
      and type = 'badge_security_alert'
      and created_at > now() - make_interval(mins => v_window)
  ) then
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    select v_told, 'badge_security_alert', 'created', m.id, m.id,
      jsonb_build_object('failures', v_count, 'window_minutes', v_window), 'applied'
      from public.members m where m.workspace_id = v_told
        and m.status = 'active' and (m.is_owner or m.co_owner = 'active');
  end if;
end;
$function$
