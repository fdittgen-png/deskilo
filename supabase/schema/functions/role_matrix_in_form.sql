-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_matrix_in_form(p_matrix jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if p_matrix is null or jsonb_typeof(p_matrix) <> 'object' then
    raise exception 'the rights of the roles are a list for each role' using errcode = 'DKN02', detail = 'configuration';
  end if;
  if p_matrix - array['co_owner', 'admin', 'member'] <> '{}'::jsonb then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  return (select coalesce(jsonb_object_agg(r.key, to_jsonb(array(
            select x from unnest(public.rights_in_form(r.value)) with ordinality l(x, n) where x = any (public.role_permission_catalog()) order by n))), '{}'::jsonb)
            from jsonb_each(p_matrix) r);
end
$function$
