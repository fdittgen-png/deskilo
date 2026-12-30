-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_clock_read(p_workspace_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_clock public.workspace_clocks;
begin
  perform pg_advisory_xact_lock_shared(public.business_clock_key(p_workspace_id));
  select * into v_clock from public.workspace_clocks c where c.workspace_id = p_workspace_id;
  return public.business_clock_remember(p_workspace_id,
    case when v_clock.chosen_at is not null then public.workspace_clock_moment(v_clock, clock_timestamp()) end);
end
$function$
