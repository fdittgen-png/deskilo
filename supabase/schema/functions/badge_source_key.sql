-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.badge_source_key(p_source text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when p_source is null or p_source = '' then null
    else encode(extensions.hmac(p_source, s.decrypted_secret, 'sha256'), 'hex') end
    from vault.decrypted_secrets s where s.name = 'deskilo_badge_source_salt';
$function$
