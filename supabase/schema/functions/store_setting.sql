-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.store_setting(p_workspace uuid, p_key text, p_value jsonb, p_note text, p_by uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope text := case when p_workspace is null then 'platform' else 'workspace' end;
  v_open public.setting_values;
begin
  perform pg_advisory_xact_lock(hashtextextended('setting:' || v_scope || ':' || coalesce(p_workspace::text, '') || ':' || p_key, 0));
  select * into v_open from public.setting_values s
   where s.scope = v_scope and s.workspace_id is not distinct from p_workspace and s.key = p_key and s.valid_to is null;
  if found then
    if v_open.value = p_value then return false; end if;
    update public.setting_values set valid_to = public.business_now(p_workspace) where id = v_open.id;
  end if;
  insert into public.setting_values (scope, workspace_id, key, value, note, changed_by)
  values (v_scope, p_workspace, p_key, p_value, coalesce(p_note, ''), p_by);
  -- The dunning rules mirror this one key (see dunning_rules_sync_setting).
  if p_workspace is not null and p_key = 'dunning.first_after_days' then
    update public.workspaces
       set dunning_rules = dunning_rules || jsonb_build_object('first_after_days', p_value)
     where id = p_workspace and (dunning_rules -> 'first_after_days') is distinct from p_value;
  end if;
  return true;
end;
$function$
