-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_billing_rules_v2(p_workspace_id uuid, p_expected jsonb, p_rules jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_stored jsonb;
  v_key text;
begin
  if not (public.has_permission(p_workspace_id, 'workspaceSettings') or public.has_permission(p_workspace_id, 'manageBilling')) then
    perform public.refuse('DKN01', null, 'not allowed to change the workspace settings');
  end if;
  select coalesce(billing_rules, '{}'::jsonb) into v_stored from public.workspaces where id = p_workspace_id for update;
  if not found then
    perform public.refuse('DKN01', null, 'not allowed to change the workspace settings');
  end if;
  if not exists (select 1 from jsonb_each(coalesce(p_rules, '{}'::jsonb)) r
                  where v_stored -> r.key is distinct from r.value) then
    return jsonb_build_object('status', 'unchanged', 'rules', v_stored);
  end if;
  for v_key in select jsonb_object_keys(coalesce(p_expected, '{}'::jsonb)) loop
    if v_stored ? v_key and v_stored -> v_key is distinct from p_expected -> v_key then
      -- DK409 is raised as 0241 raises it: refuse() takes the lettered codes only
      raise exception using errcode = 'DK409', message = 'the billing rules changed since they were read',
        detail = jsonb_build_object('key', v_key)::text;
    end if;
  end loop;
  perform public.set_billing_rules(p_workspace_id, v_stored || coalesce(p_rules, '{}'::jsonb));
  return jsonb_build_object('status', 'saved',
    'rules', (select coalesce(billing_rules, '{}'::jsonb) from public.workspaces where id = p_workspace_id));
end;
$function$
