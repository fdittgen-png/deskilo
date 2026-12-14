-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_outage_require(p_workspace_id uuid, p_till_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb;
begin
  if p_till_id is null or not public.counter_tse_required(p_workspace_id)
     or public.counter_commissioning_mode(p_workspace_id) is distinct from 'enforce' then
    return;
  end if;
  select e into v_out from jsonb_array_elements(public.counter_tse_outage_state(p_workspace_id, p_till_id)) e
   where (e ->> 'blocked')::boolean limit 1;
  if v_out is not null then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_outage_cutoff', 'operation', 'issue_receipt',
      'outage_id', v_out ->> 'outage_id', 'started_at', v_out ->> 'started_at', 'cutoff_at', v_out ->> 'cutoff_at'),
      'the TSE has not answered since before the cutoff: a new sale waits for it or for the owner''s decision');
  end if;
end;
$function$
