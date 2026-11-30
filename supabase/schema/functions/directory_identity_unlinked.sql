-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.directory_identity_unlinked()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' and new.user_id = old.user_id and new.provider = old.provider
     and new.identity_data->>'sub' is not distinct from old.identity_data->>'sub'
     and new.identity_data->>'iss' is not distinct from old.identity_data->>'iss' then
    return new;
  end if;
  update public.identity_bindings b set status='revoked', revoked_at=now()
    from public.identity_authority a
    where a.kind='oidc' and a.oidc_provider=old.provider
      and b.local_user_id=old.user_id and b.issuer=a.issuer
      and b.subject=old.identity_data->>'sub' and b.status='active';
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$
