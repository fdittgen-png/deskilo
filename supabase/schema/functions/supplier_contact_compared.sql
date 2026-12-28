-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_contact_compared(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'name', btrim(coalesce(p ->> 'name', '')),
    'role_id', nullif(p ->> 'role_id', '')::uuid,
    'email', btrim(coalesce(p ->> 'email', '')),
    'phone', btrim(coalesce(p ->> 'phone', '')),
    'note', btrim(coalesce(p ->> 'note', '')),
    'preferred', coalesce(nullif(p ->> 'preferred', '')::boolean, false));
$function$
