-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_aside_reason(p_workspace_id uuid, p_parsed jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_supplier text[] := public.einvoice_company_keys(array[p_parsed ->> 'supplier_vat_id'], '{}');
  v_number text := upper(regexp_replace(p_parsed ->> 'number', '\s', '', 'g'));
begin
  if not public.einvoice_own_company_v1(p_workspace_id, p_parsed ->> 'buyer_vat_id', p_parsed ->> 'buyer_legal_id') then
    return 'other_company';
  end if;
  if exists (select 1 from public.einvoice_inbox i
              left join public.suppliers r on r.id = i.supplier_id
              where i.workspace_id = p_workspace_id and i.source_xml is not null
                and upper(regexp_replace(i.invoice_number, '\s', '', 'g')) = v_number
                and public.einvoice_company_keys(case when i.origin = 'linked' then array[r.tax_id_entered, r.tax_identifier]
                                                      else array[i.supplier_vat_id] end, '{}') && v_supplier)
     or exists (select 1 from public.purchase_documents d
                  join public.suppliers s on s.workspace_id = d.workspace_id and s.id = d.supplier_id
                 where d.workspace_id = p_workspace_id and upper(regexp_replace(d.original_reference, '\s', '', 'g')) = v_number
                   and public.einvoice_company_keys(array[s.tax_id_entered, s.tax_identifier], '{}') && v_supplier) then
    return 'already_here';
  end if;
  return null;
end;
$function$
