-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_clock_remember(p_workspace_id uuid, p_moment timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform set_config('deskilo.clock',
    regexp_replace(coalesce(nullif(current_setting('deskilo.clock', true), ''), public.business_clocks_look()),
                   p_workspace_id::text || '=[^|]*', p_workspace_id::text || '=' || coalesce(extract(epoch from p_moment)::text, '')), true);
  return coalesce(p_moment, now());
end
$function$
