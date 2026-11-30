-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_leases_end()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.status = 'revoked' and old.status is distinct from 'revoked' then
    update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'device_revoked', token_ciphertext = null, token_nonce = null
     where terminal_id = new.id and revoked_at is null;
  end if;
  return new;
end;
$function$
