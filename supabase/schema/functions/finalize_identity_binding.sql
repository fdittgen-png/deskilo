-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.finalize_identity_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_caller uuid := auth.uid();
  v_installation uuid;
  v_authority public.identity_authority;
  v_user auth.users;
  v_subject text;
  v_via text;
  v_existing public.identity_bindings;
  v_identity jsonb;
begin
  if v_caller is null then
    raise exception 'not authenticated';
  end if;
  select installation_id into v_installation from public.installation_identity;
  select * into v_authority from public.identity_authority;
  if v_authority.kind is null then
    return jsonb_build_object('status', 'unavailable',
      'installation_id', v_installation, 'reason', 'no_authority');
  end if;

  select * into v_user from auth.users where id = v_caller;
  if v_user.id is null or v_user.deleted_at is not null
     or coalesce(v_user.is_anonymous, false)
     or coalesce(v_user.banned_until > now(), false) then
    return jsonb_build_object('status', 'ineligible',
      'installation_id', v_installation, 'reason', 'account');
  end if;

  if v_authority.kind = 'native' then
    if v_user.email_confirmed_at is null and v_user.phone_confirmed_at is null then
      return jsonb_build_object('status', 'ineligible',
        'installation_id', v_installation, 'reason', 'unverified');
    end if;
    v_subject := v_caller::text;
    v_via := 'native_authority';
  else
    -- The identity Auth itself recorded for the configured provider.
    select identity_data into v_identity from auth.identities
     where user_id = v_caller and provider = v_authority.oidc_provider
     order by created_at limit 1;
    if v_identity is null then
      return jsonb_build_object('status', 'ineligible',
        'installation_id', v_installation, 'reason', 'no_provider_identity');
    end if;
    if coalesce(v_identity->>'iss', public.identity_provider_issuer(v_authority.oidc_provider)) is distinct from v_authority.issuer then
      return jsonb_build_object('status', 'ineligible',
        'installation_id', v_installation, 'reason', 'issuer_mismatch');
    end if;
    v_subject := nullif(v_identity->>'sub', '');
    if v_subject is null then
      return jsonb_build_object('status', 'ineligible',
        'installation_id', v_installation, 'reason', 'no_subject');
    end if;
    v_via := 'oidc_identity';
  end if;

  -- Serialise every attempt on this canonical subject: two first bindings
  -- at once make one.
  perform pg_advisory_xact_lock(hashtextextended(
    v_installation::text || '|' || v_authority.issuer || '|' || v_subject, 1647));
  perform pg_advisory_xact_lock(hashtextextended(v_caller::text, 1647));

  select * into v_existing from public.identity_bindings
   where local_user_id = v_caller and status = 'active';
  if v_existing.id is not null then
    if v_existing.issuer = v_authority.issuer and v_existing.subject = v_subject then
      return jsonb_build_object('status', 'verified',
        'installation_id', v_installation, 'issuer', v_existing.issuer,
        'verified_via', v_existing.verified_via, 'bound_at', v_existing.bound_at);
    end if;
    return jsonb_build_object('status', 'conflict',
      'installation_id', v_installation, 'reason', 'local_user_bound_elsewhere');
  end if;
  if exists (select 1 from public.identity_bindings
              where installation_id = v_installation and issuer = v_authority.issuer
                and subject = v_subject and status = 'active') then
    return jsonb_build_object('status', 'conflict',
      'installation_id', v_installation, 'reason', 'subject_bound_to_another_user');
  end if;

  insert into public.identity_bindings
    (installation_id, local_user_id, issuer, subject, verified_via)
  values (v_installation, v_caller, v_authority.issuer, v_subject, v_via)
  returning * into v_existing;
  return jsonb_build_object('status', 'verified',
    'installation_id', v_installation, 'issuer', v_existing.issuer,
    'verified_via', v_existing.verified_via, 'bound_at', v_existing.bound_at);
end;
$function$
