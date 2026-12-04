-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_readiness_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_regime text;
  v_ops jsonb := '[]'::jsonb;
  v_ready boolean := true;
  o public.counter_country_operations;
  v_eff text;
  v_why text;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'viewFinances')) then
    raise exception 'not allowed to read the counter readiness' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'counterReceipts') then
    raise exception 'counter receipts are off in this business' using errcode = 'DKG01';
  end if;
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  for o in select * from public.counter_country_operations x
            where x.country_code = v_country and x.regime = v_regime
            order by array_position(array['issue_receipt', 'correct_receipt', 'reconcile_tender', 'sign_fiscal', 'export_fiscal'], x.operation) loop
    v_eff := case when o.outcome = 'supported' and o.adapter = any (public.counter_adapters())
                       and public.counter_adapter_on(p_workspace_id, o.adapter) then 'supported' else 'unavailable' end;
    v_why := case when o.outcome <> 'supported' then 'unavailable'
                  when not (o.adapter = any (public.counter_adapters())) then 'adapter_missing'
                  when v_eff = 'unavailable' then 'adapter_off' else '' end;
    v_ops := v_ops || jsonb_build_array(jsonb_build_object(
      'operation', o.operation, 'outcome', v_eff, 'registry_outcome', o.outcome, 'reason', v_why, 'note', o.reason,
      'specification', o.specification, 'specification_version', o.specification_version, 'effective_from', o.effective_from,
      'adapter', o.adapter, 'confirmed', o.confirmed));
    if o.operation in ('issue_receipt', 'reconcile_tender') and v_eff <> 'supported' then
      v_ready := false;
    end if;
  end loop;
  if jsonb_array_length(v_ops) = 0 then
    v_ready := false;
  end if;
  return jsonb_build_object('country', v_country, 'fiscal_obligation', v_regime, 'ready', v_ready, 'operations', v_ops);
end;
$function$
