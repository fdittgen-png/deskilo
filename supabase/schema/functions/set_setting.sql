-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_setting(p_workspace uuid, p_key text, p_value jsonb, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.setting_definitions;
  v_problem text;
  v_changed boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated() then raise exception 'not allowed'; end if;
  select * into d from public.setting_definitions where key = p_key;
  if not found then raise exception 'unknown setting %', p_key; end if;
  if not d.editable then raise exception 'the setting % is a guardrail and cannot be changed', p_key; end if;
  if p_workspace is null then
    if not ('platform' = any (d.scopes)) then raise exception 'the setting % has no platform value', p_key; end if;
    if not public.is_platform_owner() then raise exception 'platform owners only' using errcode = 'DKN01'; end if;
  else
    if not ('workspace' = any (d.scopes)) then raise exception 'the setting % is not set per workspace', p_key; end if;
    if not public.has_permission(p_workspace, d.edit_permission) then
      raise exception 'not allowed to change this setting';
    end if;
    if not public.feature_effective(p_workspace, 'configurableSettings') then
      raise exception 'configurable settings are switched off for this workspace';
    end if;
  end if;
  v_problem := public.setting_value_problem(d.type, p_value, d.min_value, d.max_value, d.floor_value, d.choices);
  if v_problem is not null then raise exception 'the value of % is refused: %', p_key, v_problem; end if;
  if p_key = 'stock.invoice_sale_place' and p_workspace is not null then
    p_value := public.invoice_sale_place_value(p_workspace, p_value);
  end if;
  v_changed := public.store_setting(p_workspace, p_key, p_value, p_note, auth.uid());
  if v_changed then
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'setting_set',
            (case when p_workspace is null then 'platform_owner:' else 'member:' end) || auth.uid(),
            jsonb_build_object('key', p_key, 'workspace_id', p_workspace, 'value', p_value));
  end if;
  return jsonb_build_object('status', case when v_changed then 'saved' else 'unchanged' end,
                            'value', public.setting_value(p_workspace, p_key));
end;
$function$
