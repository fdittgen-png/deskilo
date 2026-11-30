-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_roles_import(p_workspace_id uuid, p_roles jsonb, p_mode text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  v_perm text;
  v_changes boolean := false;
  v_current public.workspace_roles%rowtype;
begin
  if p_roles is null then return; end if;

  for e in select jsonb_array_elements(p_roles) loop
    if e->>'key' in ('owner', 'co_owner', 'admin', 'member') then
      raise exception 'the built-in roles are not redefined here';
    end if;
    for v_perm in select jsonb_array_elements_text(coalesce(e->'permissions', '[]'::jsonb)) loop
      if not (v_perm = any(public.role_permission_catalog())) then
        raise exception 'unknown permission %', v_perm;
      end if;
    end loop;

    select * into v_current from public.workspace_roles r
     where r.workspace_id = p_workspace_id and r.key = e->>'key';

    if not found then
      v_changes := true;
    elsif v_current.permissions is distinct from
            coalesce((select array_agg(value)
                        from jsonb_array_elements_text(e->'permissions')), '{}'::text[])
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
    raise exception 'only an owner defines the roles of a workspace';
  end if;

  if not v_changes then return; end if;

  for e in select jsonb_array_elements(p_roles) loop
    insert into public.workspace_roles
      (workspace_id, key, permissions, names, sort_order, active)
    values (p_workspace_id, e->>'key',
            coalesce((select array_agg(value) from jsonb_array_elements_text(e->'permissions')),
                     '{}'::text[]),
            coalesce(e->'names', '{}'::jsonb),
            coalesce((e->>'sort_order')::int, 0),
            coalesce((e->>'active')::boolean, true))
    on conflict (workspace_id, key) do update
      set permissions = excluded.permissions, names = excluded.names,
          sort_order = excluded.sort_order, active = excluded.active;
  end loop;

  if p_mode = 'mirror' then
    update public.workspace_roles r set active = false
     where r.workspace_id = p_workspace_id
       and not r.builtin
       and r.key <> 'personal_data_admin'
       and not exists (select 1 from jsonb_array_elements(p_roles) e
                        where e.value->>'key' = r.key);
  end if;
end $function$
