-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_vat_rate_usable(p_workspace_id uuid, p_tables jsonb, p_label text, p_held uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
      (select bool_or(coalesce((e.value->>'active')::boolean, true))
         from jsonb_array_elements(case when jsonb_typeof(p_tables->'vat_rates') = 'array' then p_tables->'vat_rates' else '[]'::jsonb end) e
        where e.value->>'label' = p_label),
      exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.label = p_label and r.active))
    or exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.id = p_held and r.label = p_label)
$function$
