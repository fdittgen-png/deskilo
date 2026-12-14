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
begin
  -- who closes a session sweeps after it; a business with no TSE connected has nothing to sweep
  v_me := public.counter_till_or_finance_actor(p_workspace_id);
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    return jsonb_build_object('pending', '[]'::jsonb, 'remaining', 0);
  end if;
  return jsonb_build_object(
    'pending', coalesce((select jsonb_agg(public.counter_tse_tx_brief(t) order by t.created_datetime)
                           from (select * from public.counter_tse_transactions x
                                  where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null
                                  order by x.created_datetime limit v_limit) t), '[]'::jsonb),
    'remaining', greatest((select count(*) from public.counter_tse_transactions x
                            where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null) - v_limit, 0));
end;
$function$
