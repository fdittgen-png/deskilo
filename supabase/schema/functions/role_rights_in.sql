-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_rights_in(p_matrix jsonb, p_role text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when not coalesce(p_matrix, '{}'::jsonb) ? p_role then public.role_default_permissions(p_role)
              when jsonb_typeof(p_matrix -> p_role) = 'array' then array(select jsonb_array_elements_text(p_matrix -> p_role))
              else '{}'::text[] end;
$function$
