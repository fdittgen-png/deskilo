-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_set_installation_roles(p_roles text[], p_installation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_roles text[];
  v_current text[];
  v_workspaces bigint;
  v_members bigint;
begin
  perform pg_advisory_xact_lock(hashtextextended('installation_roles', 2561));
  -- The operator names the installation they inspected; another database
  -- answering is a mismatched target, not a request to honour.
  if p_installation_id is not null
     and p_installation_id is distinct from public.installation_id() then
    raise exception 'this database is installation %, not %',
      public.installation_id(), p_installation_id using errcode = '55000';
  end if;
  select array_agg(distinct r order by r) into v_roles
    from unnest(coalesce(p_roles, '{}'::text[])) r;
  if v_roles is null
     or not (v_roles <@ array['personal_home', 'workspace_host']::text[]) then
    raise exception 'roles must be a non-empty subset of personal_home, workspace_host'
      using errcode = '22023';
  end if;
  select roles into v_current from public.installation_identity;
  if not ('workspace_host' = any (v_roles)) then
    select count(*) into v_workspaces from public.workspaces;
    select count(*) into v_members from public.members;
    if v_workspaces > 0 or v_members > 0 then
      raise exception 'a personal home hosts no workspace: this installation holds % workspaces and % members; nothing was changed or deleted',
        v_workspaces, v_members using errcode = 'DKR02';
    end if;
  end if;
  if v_current = v_roles then
    return jsonb_build_object('roles', to_jsonb(v_roles), 'unchanged', true);
  end if;
  update public.installation_identity set roles = v_roles;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'installation_roles_set', 'operator',
          jsonb_build_object('from', to_jsonb(v_current), 'to', to_jsonb(v_roles)));
  return jsonb_build_object('roles', to_jsonb(v_roles), 'unchanged', false);
end;
$function$
