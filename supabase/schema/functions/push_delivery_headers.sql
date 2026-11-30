-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.push_delivery_headers(p_anon_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_secret text;
begin
  select decrypted_secret into v_secret from vault.decrypted_secrets
   where name = 'deskilo_push_shared_secret';
  return jsonb_build_object(
    'Authorization','Bearer ' || p_anon_key,
    'Content-Type','application/json') ||
    case when nullif(v_secret,'') is null then '{}'::jsonb
      else jsonb_build_object('x-deskilo-push-secret',v_secret) end;
end;
$function$
