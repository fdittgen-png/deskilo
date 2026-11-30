-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.protect_identity_federation_client()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' then
    raise exception 'identity clients are disabled, never forgotten';
  end if;
  if new.client_id <> old.client_id or
     new.target_installation_id <> old.target_installation_id or
     new.target_auth_url <> old.target_auth_url or new.purpose <> old.purpose then
    raise exception 'identity client target is immutable';
  end if;
  return new;
end;
$function$
