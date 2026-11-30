-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_identity_authority()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() then raise exception 'native client required'; end if;
  return (select jsonb_build_object('installation_id', i.installation_id,
    'kind', a.kind, 'issuer', a.issuer, 'provider', a.oidc_provider)
    from public.installation_identity i cross join public.identity_authority a
    where a.kind = 'oidc' and a.oidc_provider = 'custom:deskilo');
end;
$function$
