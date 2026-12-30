-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_now(p_workspace_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_known text := coalesce(current_setting('deskilo.clock', true), '');
  v_at integer;
  v_moment text;
begin
  if v_known = '' then v_known := public.business_clocks_look(); end if;
  if v_known = '-' then return now(); end if;
  v_at := strpos(v_known, p_workspace_id::text || '=');
  if coalesce(v_at, 0) = 0 then return now(); end if;
  v_moment := split_part(substr(v_known, v_at + 37), '|', 1);
  if v_moment = '?' then return public.business_clock_read(p_workspace_id); end if;
  if v_moment = '' then return now(); end if;
  return 'epoch'::timestamptz + make_interval(secs => v_moment::double precision);
end
$function$
