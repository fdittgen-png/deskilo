-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_bindings_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.installation_id <> old.installation_id
     or new.local_user_id <> old.local_user_id
     or new.issuer <> old.issuer
     or new.subject <> old.subject
     or new.verified_via <> old.verified_via
     or new.bound_at <> old.bound_at then
    raise exception 'an identity binding is revoked, never rewritten';
  end if;
  if old.status = 'revoked' and new.status <> 'revoked' then
    raise exception 'a revoked identity binding stays revoked';
  end if;
  return new;
end;
$function$
