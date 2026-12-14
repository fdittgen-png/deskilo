-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_require_operation(p_workspace_id uuid, p_operation text)
 RETURNS counter_country_operations
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.counter_country_operations;
  v_country text;
  v_regime text;
  v_why text;
begin
  v_row := public.counter_operation_row(p_workspace_id, p_operation);
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  if v_row.id is null then
    v_why := 'no_row';
  elsif v_row.outcome <> 'supported' then
    v_why := 'unavailable';
  elsif not (v_row.adapter = any (public.counter_adapters())) then
    v_why := 'adapter_missing';
  elsif not public.counter_adapter_on(p_workspace_id, v_row.adapter) then
    v_why := 'adapter_off';
  end if;
  if v_why is not null then
    raise exception 'this operation is not supported here: %', p_operation using errcode = 'DKL01',
      detail = jsonb_build_object('operation', p_operation, 'country', v_country, 'fiscal_obligation', v_regime, 'reason', v_why)::text;
  end if;
  if p_operation in ('issue_receipt', 'settle_invoice') then
    perform public.counter_commissioning_require(p_workspace_id, null, null, p_operation);
  end if;
  return v_row;
end;
$function$
