-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_minutes_run(p_workspace_id uuid, p_from timestamp with time zone, p_until timestamp with time zone, p_stops boolean, p_made jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_at timestamptz := date_trunc('minute', p_from);
  -- what people did last may be due at once: the first minute always runs, and the one after a minute in which something was done
  v_again boolean := true;
  v_now jsonb;
begin
  loop
    v_at := case when v_again then v_at + make_interval(mins => 1) else public.business_next_minute(p_workspace_id, v_at, p_until) end;
    exit when v_at is null or v_at > p_until;
    v_now := public.business_minute_run(p_workspace_id, v_at, v_at, p_stops);
    -- The timetable counts each entry it looked at, also when nothing was new. A notice that is told makes nothing else due, but a run
    -- of them ends at two hundred.
    v_again := v_now - 'deskilo-sessions-ahead' - 'deskilo-session-notices' <> '{}'::jsonb or (v_now ->> 'deskilo-session-notices')::integer >= 200;
    select p_made || coalesce(jsonb_object_agg(e.key, e.value::integer + coalesce((p_made ->> e.key)::integer, 0)), '{}') into p_made from jsonb_each_text(v_now) e;
  end loop;
  return p_made;
end
$function$
