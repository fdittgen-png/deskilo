-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_record_has_tax_number(p_workspace_id uuid, p_supplier_id uuid, p_vat_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select count(*) filter (where s.id = p_supplier_id) = 1 and count(*) = 1
    from public.suppliers s
   where s.workspace_id = p_workspace_id and s.tax_identifier <> ''
     and s.tax_identifier = public.supplier_tax_identifier(p_vat_id) ->> 'value';
$function$
