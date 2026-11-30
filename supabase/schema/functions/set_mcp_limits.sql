-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_mcp_limits(p_calls_per_minute integer, p_mutations_per_minute integer, p_workspace_calls_per_day integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.mcp_limits;
begin
  if public.mcp_is_delegated() then
    raise exception 'limits are set in the Deskilo app, not by an assistant';
  end if;
  perform public.require_database_reviewer();
  if p_calls_per_minute is null or p_calls_per_minute not between 1 and 60
     or p_mutations_per_minute is null or p_mutations_per_minute not between 1 and 10
     or p_workspace_calls_per_day is null or p_workspace_calls_per_day not between 1 and 10000 then
    raise exception 'a limit may only be lowered: at most 60 calls and 10 mutations a minute, 10000 calls a day';
  end if;
  update public.mcp_limits
     set calls_per_minute = p_calls_per_minute,
         mutations_per_minute = p_mutations_per_minute,
         workspace_calls_per_day = p_workspace_calls_per_day
   where singleton
  returning * into v;
  return jsonb_build_object(
    'calls_per_minute', v.calls_per_minute,
    'mutations_per_minute', v.mutations_per_minute,
    'workspace_calls_per_day', v.workspace_calls_per_day);
end;
$function$
