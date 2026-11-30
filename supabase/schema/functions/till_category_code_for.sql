-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_category_code_for(p_workspace_id uuid, p_name text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_base text := left(coalesce(nullif(btrim(regexp_replace(lower(btrim(coalesce(p_name, ''))), '[^a-z0-9]+', '_', 'g'), '_'), ''),
                               'category'), 36);
  v_code text := v_base;
  v_n integer := 1;
begin
  while exists (select 1 from public.till_categories c where c.workspace_id = p_workspace_id and c.code = v_code) loop
    v_n := v_n + 1;
    v_code := v_base || '_' || v_n;
  end loop;
  return v_code;
end;
$function$
