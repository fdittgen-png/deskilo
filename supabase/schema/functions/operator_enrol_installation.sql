-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_enrol_installation(p_installation_id uuid, p_origin text, p_publishable_key text, p_roles text[], p_capability_versions text[], p_accepting_new_workspaces boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_origin text := nullif(lower(trim(trailing '/' from trim(coalesce(p_origin, '')))), '');
  v_key text := nullif(trim(coalesce(p_publishable_key, '')), '');
  v_roles text[];
  v_caps text[];
  v_other uuid;
  v_before jsonb;
  v_after jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('enrolled_installations', 2562));
  if not exists (select 1 from public.installation_identity
                  where 'personal_home' = any (roles)) then
    raise exception 'this installation is not a personal home: it enrols no workspace installation'
      using errcode = '55000';
  end if;
  if p_installation_id is null or p_accepting_new_workspaces is null then
    raise exception 'an enrolment names the installation and whether it accepts new workspaces'
      using errcode = '22023';
  end if;
  if p_installation_id = public.installation_id() then
    raise exception 'an installation does not enrol itself' using errcode = '22023';
  end if;
  if v_origin is null or v_origin !~ '^https://[a-z0-9-]+(\.[a-z0-9-]+)+(:[0-9]{1,5})?$' then
    raise exception 'an installation is enrolled by its HTTPS origin, without a path'
      using errcode = '22023';
  end if;
  -- A publishable key, by 0565's classification: a secret is refused
  -- before it is stored.
  if not public.is_publishable_backend_key(v_key) then
    raise exception 'an installation is enrolled with its publishable key, never a secret one'
      using errcode = '22023';
  end if;
  select array_agg(distinct r order by r) into v_roles
    from unnest(coalesce(p_roles, '{}'::text[])) r;
  if v_roles is null
     or not (v_roles <@ array['personal_home', 'workspace_host']::text[])
     or not ('workspace_host' = any (v_roles)) then
    raise exception 'only an installation that hosts workspaces is enrolled'
      using errcode = '22023';
  end if;
  select array_agg(distinct c order by c) into v_caps
    from unnest(coalesce(p_capability_versions, '{}'::text[])) c;
  if v_caps is null or exists (select 1 from unnest(v_caps) c where c !~ '^[a-z]+@[0-9]+$')
     or not ('workspace@1' = any (v_caps)) then
    raise exception 'the installation must advertise workspace@1' using errcode = '22023';
  end if;
  select installation_id into v_other from public.enrolled_installations
   where origin = v_origin and installation_id <> p_installation_id;
  if v_other is not null then
    raise exception 'the origin % is already enrolled for installation %', v_origin, v_other
      using errcode = '23505';
  end if;
  select jsonb_build_object('origin', origin, 'publishable_key', publishable_key,
           'roles', to_jsonb(roles), 'capability_versions', to_jsonb(capability_versions),
           'accepting_new_workspaces', accepting_new_workspaces, 'enabled', enabled)
    into v_before
    from public.enrolled_installations where installation_id = p_installation_id;
  v_after := jsonb_build_object('origin', v_origin, 'publishable_key', v_key,
    'roles', to_jsonb(v_roles), 'capability_versions', to_jsonb(v_caps),
    'accepting_new_workspaces', p_accepting_new_workspaces, 'enabled', true);
  if v_before = v_after then
    return jsonb_build_object('installation_id', p_installation_id, 'status', 'enrolled',
                              'unchanged', true);
  end if;
  insert into public.enrolled_installations as e
    (installation_id, origin, publishable_key, roles, capability_versions,
     accepting_new_workspaces)
  values (p_installation_id, v_origin, v_key, v_roles, v_caps, p_accepting_new_workspaces)
  on conflict (installation_id) do update
    set origin = excluded.origin,
        publishable_key = excluded.publishable_key,
        roles = excluded.roles,
        capability_versions = excluded.capability_versions,
        accepting_new_workspaces = excluded.accepting_new_workspaces,
        enabled = true,
        revoked_at = null,
        enrolled_at = case when e.enabled then e.enrolled_at else now() end;
  -- The key is publishable, but the audit names what changed, not keys.
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'installation_enrolled', 'operator',
          jsonb_build_object('enrolled_installation_id', p_installation_id,
            'from', v_before - 'publishable_key', 'to', v_after - 'publishable_key',
            'key_changed', v_before is null
                           or v_before->>'publishable_key' is distinct from v_key));
  return jsonb_build_object('installation_id', p_installation_id, 'status', 'enrolled',
                            'unchanged', false);
end;
$function$
