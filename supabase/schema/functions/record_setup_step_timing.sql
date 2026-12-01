-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_setup_step_timing(p_workspace_id uuid, p_step text, p_opened_at timestamp with time zone, p_seconds integer)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace reports a setup session'
      using errcode = '42501';
  end if;
  if not public.setup_step_catalogue() @> jsonb_build_array(jsonb_build_object('id', p_step)) then
    raise exception 'the setup guide has no step %', coalesce(p_step, '(none)')
      using errcode = '22023';
  end if;
  if p_opened_at is null or p_seconds is null or p_seconds < 0 then
    raise exception 'a setup session is when its page opened and how long it took'
      using errcode = '22023';
  end if;
  -- A shoot with invented people is not a setup session.
  if public.feature_effective(p_workspace_id, 'recordingPrivacy') then
    return false;
  end if;
  insert into public.setup_step_timings (workspace_id, step, opened_at, duration_seconds)
  values (p_workspace_id, p_step, p_opened_at, p_seconds)
  on conflict on constraint setup_step_timings_key do nothing;
  return found;
end;
$function$
