-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_commissioning_require(p_workspace_id uuid, p_till_id uuid, p_release text, p_operation text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state jsonb;
begin
  if public.counter_commissioning_mode(p_workspace_id) is distinct from 'enforce' then
    return;
  end if;
  v_state := public.counter_commissioning_state(p_workspace_id, p_till_id, p_release);
  if v_state ->> 'state' = 'not_commissioned' then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'not_commissioned', 'operation', p_operation,
      'country', (select w.country_code from public.workspaces w where w.id = p_workspace_id), 'till_id', p_till_id,
      'missing', v_state -> 'missing', 'exemption_lapsed_at', v_state -> 'exemption_lapsed_at'),
      'this till is not commissioned here: its evidence is missing or stale, and no exemption runs');
  end if;
end;
$function$
