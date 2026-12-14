-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_status_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.counter_tse_connections;
begin
  if not public.has_permission(p_workspace_id, 'manageSites') then
    perform public.refuse('DKN01', null, 'only who manages the sites reads the TSE connection');
  end if;
  select * into v_row from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then
    return jsonb_build_object('connected', false);
  end if;
  return jsonb_build_object(
    'connected', true,
    'provider', v_row.provider,
    'tss_id', v_row.tss_id,
    'environment', v_row.environment,
    'secrets_set', coalesce((select jsonb_agg(k order by k) from jsonb_object_keys(v_row.config) k), '[]'::jsonb),
    'clients', (select count(*) from public.counter_tse_clients c where c.workspace_id = p_workspace_id),
    'open_outages', (select count(*) from public.counter_tse_outages o where o.workspace_id = p_workspace_id and o.ended_at is null),
    'open_transactions', (select count(*) from public.counter_tse_transactions t where t.workspace_id = p_workspace_id
                            and t.state in ('requested', 'unknown') and t.close_reason is null),
    'closing_transactions', (select count(*) from public.counter_tse_transactions t where t.workspace_id = p_workspace_id
                               and t.state in ('requested', 'unknown') and t.close_reason is not null));
end;
$function$
