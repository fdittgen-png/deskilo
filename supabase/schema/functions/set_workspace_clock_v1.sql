-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_clock_v1(p_workspace_id uuid, p_local timestamp without time zone, p_revision bigint, p_runs boolean DEFAULT false, p_which text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.workspace_clocks;
  v_why text;
  v_now timestamptz;
  v_chosen timestamptz;
  v_later boolean;
begin
  c := public.workspace_clock_actor(p_workspace_id, p_revision);
  v_why := public.workspace_clock_refusal(p_workspace_id);
  if v_why is not null then
    perform public.refuse('DKT02', jsonb_build_object('reason', v_why), 'this business can have no chosen date: ' || v_why);
  end if;
  v_chosen := date_trunc('minute', public.workspace_local_moment(p_workspace_id, p_local, p_which));
  v_now := public.business_now(p_workspace_id);
  v_later := public.business_day(p_workspace_id, v_chosen) > public.business_day(p_workspace_id, v_now);
  -- To a later day it does not jump: it stays where it is until each day between has been run. There, and in the minute it
  -- already stands in, its seconds go on: a row made now is never older than the last one.
  insert into public.workspace_clocks as w (workspace_id, chosen_at, stands_at, moved_at, arrived, runs, set_at, set_by)
  values (p_workspace_id, v_chosen, case when v_later or v_chosen = date_trunc('minute', v_now) then v_now else v_chosen end, clock_timestamp(), not v_later, coalesce(p_runs, false), clock_timestamp(), auth.uid())
  on conflict (workspace_id) do update
    set chosen_at = excluded.chosen_at, stands_at = excluded.stands_at, moved_at = excluded.moved_at, arrived = excluded.arrived,
        runs = excluded.runs, set_at = excluded.set_at, set_by = excluded.set_by;
  perform set_config('deskilo.clock', '', true);
  if not v_later then perform public.workspace_days_again_from(p_workspace_id, public.business_day(p_workspace_id, v_chosen)); end if;
  return public.workspace_clock_v1(p_workspace_id);
end
$function$
