-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_roles_import(p_workspace_id uuid, p_roles jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  v_rights text[];
  v_left jsonb := '[]';
  v_changes boolean := false;
  v_current public.workspace_roles;
  v_actor uuid;
begin
  if p_roles is null then return v_left; end if;

  for e in select jsonb_array_elements(p_roles) loop
    if e->>'key' in ('owner', 'co_owner', 'admin', 'member') then
      raise exception 'the built-in roles are not redefined here' using errcode = 'DKN02', detail = 'role_key';
    end if;
    v_rights := public.known_rights(case when e ? 'permissions' then e->'permissions' else '[]'::jsonb end);

    select * into v_current from public.workspace_roles r
     where r.workspace_id = p_workspace_id and r.key = e->>'key';

    if not found then
      v_changes := true;
    elsif v_current.permissions is distinct from v_rights
       or v_current.names is distinct from coalesce(e->'names', '{}'::jsonb)
       or v_current.sort_order is distinct from coalesce((e->>'sort_order')::int, 0)
       or v_current.active is distinct from coalesce((e->>'active')::boolean, true)
    then
      v_changes := true;
    end if;
  end loop;

  if p_mode = 'mirror' and exists (
       select 1 from public.workspace_roles r
        where r.workspace_id = p_workspace_id
          and r.active
          and not r.builtin
          and r.key <> 'personal_data_admin'
          and not exists (select 1 from jsonb_array_elements(p_roles) e2
                           where e2.value->>'key' = r.key))
  then
    v_changes := true;
  end if;

  if v_changes and (auth.uid() is null or not public.is_owner_of(p_workspace_id)) then
    raise exception 'only an owner defines the roles of a workspace' using errcode = 'DKN01';
  end if;

  if not v_changes then return v_left; end if;
  v_actor := (public.my_active_member(p_workspace_id)).id;

  for e in select jsonb_array_elements(p_roles) loop
    if (public.own_role_change(p_workspace_id, v_actor, e->>'key',
          public.known_rights(case when e ? 'permissions' then e->'permissions' else '[]'::jsonb end),
          coalesce(e->'names', '{}'::jsonb), coalesce((e->>'sort_order')::int, 0), coalesce((e->>'active')::boolean, true), true)
          ->> 'pending')::boolean then
      v_left := v_left || jsonb_build_object('entity', 'workspace_roles', 'code', 'waits', 'name', e->>'key');
    end if;
  end loop;

  if p_mode = 'mirror' then
    for v_current in select * from public.workspace_roles r
                      where r.workspace_id = p_workspace_id and r.active and not r.builtin and r.key <> 'personal_data_admin'
                        and not exists (select 1 from jsonb_array_elements(p_roles) x where x.value->>'key' = r.key)
                      order by r.key loop
      if (public.own_role_change(p_workspace_id, v_actor, v_current.key, v_current.permissions, v_current.names,
            v_current.sort_order, false, true) ->> 'pending')::boolean then
        v_left := v_left || jsonb_build_object('entity', 'workspace_roles', 'code', 'waits', 'name', v_current.key);
      end if;
    end loop;
  end if;
  return v_left;
end
$function$
