-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_secret_put(p_value text)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select vault.create_secret(p_value, 'deskilo_remote_link_' || gen_random_uuid(), 'DesKilo link of two businesses on different servers')
$function$
