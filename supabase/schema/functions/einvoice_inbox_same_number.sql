-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_same_number(p_workspace_id uuid, p_parsed jsonb, p_supplier_id uuid)
 RETURNS SETOF einvoice_inbox
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select i.*
    from public.einvoice_inbox i
    left join public.suppliers s on s.id = i.supplier_id
    left join public.suppliers own on own.id = p_supplier_id and own.workspace_id = p_workspace_id
   where i.workspace_id = p_workspace_id
     and upper(regexp_replace(i.invoice_number, '\s', '', 'g')) = upper(regexp_replace(p_parsed ->> 'number', '\s', '', 'g'))
     and (i.supplier_id = p_supplier_id
          or public.einvoice_company_keys(array[i.supplier_vat_id, s.tax_id_entered, s.tax_identifier], '{}')
             && public.einvoice_company_keys(array[p_parsed ->> 'supplier_vat_id', own.tax_id_entered, own.tax_identifier], '{}'));
$function$
