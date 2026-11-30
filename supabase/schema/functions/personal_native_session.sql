-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.personal_native_session()
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  v_claims jsonb := coalesce(nullif(current_setting('request.jwt.claims', true), ''),
                             '{}')::jsonb;
begin
  if v_claims ? 'client_id' or coalesce(v_claims->>'role', '') = 'deskilo_identity' then
    return false;
  end if;
  if auth.uid() is null then
    return true;
  end if;
  return public.personal_account_recognised();
end;
$function$
