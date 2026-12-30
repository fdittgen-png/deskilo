-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_sweep_v1(p_workspace_id uuid, p_limit integer DEFAULT 20)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_limit int := least(greatest(coalesce(p_limit, 20), 1), 100);
  v_pending jsonb := '[]'::jsonb;
  v_waiting int;
begin
  -- who closes a session sweeps after it; a business with no TSE connected has nothing to sweep
  v_me := public.counter_till_or_finance_actor(p_workspace_id);
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    return jsonb_build_object('pending', '[]'::jsonb, 'remaining', 0);
  end if;
  -- what the device answers about a business at rest could not be written down, so nothing of it is handed over: all of it waits
  if not public.business_at_rest(p_workspace_id) then
    -- A second sweep at the same moment does not wait: it takes those behind the ones this one holds.
    with listed as (
      select x.id, coalesce(x.close_tried_at, x.created_datetime) as turn -- real time: who waits longest
        from public.counter_tse_transactions x
       where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null
       order by coalesce(x.close_tried_at, x.created_datetime), x.created_datetime -- real time: who waits longest
       limit v_limit for update skip locked
    ), tried as (
      update public.counter_tse_transactions t set close_tried_at = now() -- real time: when a sweep tried
        from listed l where t.id = l.id returning t as tx, l.turn, t.created_datetime -- real time: who waits longest
    )
    select coalesce(jsonb_agg(public.counter_tse_tx_brief(r.tx) order by r.turn, r.created_datetime), '[]'::jsonb) -- real time: who waits longest
      into v_pending from tried r;
  end if;
  select count(*) into v_waiting from public.counter_tse_transactions x
   where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null;
  return jsonb_build_object('pending', v_pending, 'remaining', v_waiting - jsonb_array_length(v_pending));
end;
$function$
