-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_set_personal_home(p_kind text, p_url text DEFAULT NULL::text, p_key text DEFAULT NULL::text, p_installation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_roles text[];
  v_url text := nullif(lower(trim(trailing '/' from trim(coalesce(p_url, '')))), '');
  v_key text := nullif(trim(coalesce(p_key, '')), '');
  v_before jsonb;
  v_after jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('installation_roles', 2561));
  if p_installation_id is not null
     and p_installation_id is distinct from public.installation_id() then
    raise exception 'this database is installation %, not %',
      public.installation_id(), p_installation_id using errcode = '55000';
  end if;
  if p_kind is null or p_kind not in ('unset', 'self', 'endpoint') then
    raise exception 'the personal home is unset, self or endpoint' using errcode = '22023';
  end if;
  select roles,
         jsonb_build_object('kind', personal_home_kind, 'url', personal_home_url)
    into v_roles, v_before
    from public.installation_identity;
  if p_kind = 'endpoint' then
    if v_url is null or v_url !~ '^https://[a-z0-9-]+(\.[a-z0-9-]+)+(:[0-9]{1,5})?$' then
      raise exception 'a personal home is named by its HTTPS origin, without a path'
        using errcode = '22023';
    end if;
    if not public.is_publishable_backend_key(v_key) then
      raise exception 'a personal home is named with its publishable key, never a secret one'
        using errcode = '22023';
    end if;
    if 'personal_home' = any (v_roles) then
      raise exception 'this installation is a personal home: it names no other one'
        using errcode = 'DKR03';
    end if;
  else
    if v_url is not null or v_key is not null then
      raise exception 'only an endpoint declaration carries a URL and a key'
        using errcode = '22023';
    end if;
    if p_kind = 'self' and not ('personal_home' = any (v_roles)) then
      raise exception 'this installation is not a personal home: it cannot name itself'
        using errcode = 'DKR03';
    end if;
  end if;
  v_after := jsonb_build_object('kind', p_kind, 'url', v_url);
  if v_before = v_after
     and (p_kind <> 'endpoint'
          or (select personal_home_key from public.installation_identity) = v_key) then
    return v_after || jsonb_build_object('unchanged', true);
  end if;
  update public.installation_identity
     set personal_home_kind = p_kind,
         personal_home_url = case when p_kind = 'endpoint' then v_url end,
         personal_home_key = case when p_kind = 'endpoint' then v_key end;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'personal_home_set', 'operator',
          jsonb_build_object('from', v_before, 'to', v_after));
  return v_after || jsonb_build_object('unchanged', false);
end;
$function$
