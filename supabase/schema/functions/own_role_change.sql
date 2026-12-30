-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.own_role_change(p_workspace_id uuid, p_actor uuid, p_key text, p_permissions text[], p_names jsonb, p_sort_order integer, p_active boolean, p_import boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_now public.workspace_roles;
  v_added text[];
  v_removed text[];
  v_id uuid;
  v_payload jsonb;
  v_event uuid;
begin
  -- one change of a role at a time, a new key included
  perform 1 from public.workspaces where id = p_workspace_id for no key update;
  select * into v_now from public.workspace_roles r where r.workspace_id = p_workspace_id and r.key = p_key;
  v_id := coalesce(v_now.id, gen_random_uuid());
  v_added := public.rights_beyond(p_permissions, v_now.permissions);
  v_removed := public.rights_beyond(v_now.permissions, p_permissions);

  if cardinality(v_added) + cardinality(v_removed) > 0 or (v_now.id is not null and v_now.active <> p_active) then
    -- a role that comes back into use hands on everything it carries
    perform public.require_rights_handed_on(p_actor,
      case when p_active and v_now.id is not null and not v_now.active then p_permissions else v_added end);
    v_payload := jsonb_build_object('role', p_key, 'role_key', p_key, 'role_id', v_id, 'role_names', p_names,
      'added', to_jsonb(v_added), 'removed', to_jsonb(v_removed),
      'before', case when v_now.id is not null then to_jsonb(public.rights_beyond(v_now.permissions, '{}')) end,
      'after', to_jsonb(public.rights_beyond(p_permissions, '{}')),
      'active_before', v_now.active, 'active_after', p_active,
      'holders', (select count(*) from public.workspace_role_members h join public.members m on m.id = h.member_id and m.status = 'active'
                   where h.role_id = v_now.id));
    if v_now.id is null then v_payload := v_payload || jsonb_build_object('sort_order', p_sort_order); end if;
    if public.role_change_needs_second(p_workspace_id, p_import) then
      v_event := public.role_change_waits(p_workspace_id, p_actor, v_payload, array['role_id', 'role_names', 'sort_order']);
      update public.workspace_roles set names = p_names, sort_order = p_sort_order where id = v_now.id;
      return jsonb_build_object('pending', true, 'event_id', v_event,
        'role_id', (select e.payload -> 'role_id' from public.events e where e.id = v_event));
    end if;
    perform public.record_applied_event(p_workspace_id, 'matrix_change', p_actor, p_actor, v_payload);
  end if;

  insert into public.workspace_roles (id, workspace_id, key, permissions, names, sort_order, active)
  values (v_id, p_workspace_id, p_key, p_permissions, p_names, p_sort_order, p_active)
  on conflict (workspace_id, key) do update
    set permissions = excluded.permissions, names = excluded.names,
        sort_order = excluded.sort_order, active = excluded.active;
  return jsonb_build_object('pending', false, 'role_id', v_id);
end
$function$
