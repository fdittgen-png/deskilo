-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.base_role_change(p_workspace_id uuid, p_actor uuid, p_role text, p_after text[], p_permission text DEFAULT NULL::text, p_import boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_matrix jsonb;
  v_now text[];
  v_added text[];
  v_removed text[];
  v_payload jsonb;
begin
  select role_permissions into v_matrix from public.workspaces where id = p_workspace_id for no key update;
  v_now := public.role_rights_in(v_matrix, p_role);
  v_added := public.rights_beyond(p_after, v_now);
  v_removed := public.rights_beyond(v_now, p_after);
  if cardinality(v_added) + cardinality(v_removed) = 0 then return jsonb_build_object('pending', false); end if;
  if not p_import then perform public.require_rights_handed_on(p_actor, v_added); end if;

  v_payload := jsonb_build_object('role', p_role, 'before', coalesce(v_matrix -> p_role, 'null'::jsonb),
      'added', to_jsonb(v_added), 'removed', to_jsonb(v_removed))
    || case when p_permission is null then jsonb_build_object('after', to_jsonb(p_after))
            else jsonb_build_object('permission', p_permission, 'enabled', cardinality(v_added) > 0) end;
  if public.role_change_needs_second(p_workspace_id, p_import) then
    return jsonb_build_object('pending', true, 'event_id', public.role_change_waits(p_workspace_id, p_actor, v_payload,
      case when p_permission is null then '{}'::text[] else array['before'] end));
  end if;
  if p_import then
    null;
  elsif p_permission is null then
    perform public.set_role_permissions(p_workspace_id, p_role, p_after);
  else
    perform public.set_role_permission(p_workspace_id, p_role, p_permission, cardinality(v_added) > 0);
  end if;
  perform public.record_applied_event(p_workspace_id, 'matrix_change', p_actor, p_actor, v_payload);
  return jsonb_build_object('pending', false);
end
$function$
