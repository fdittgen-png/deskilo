-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_aside_reason(p_workspace_id uuid, p_parsed jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_buyer text[] := public.einvoice_company_keys(array[p_parsed ->> 'buyer_vat_id'], array[p_parsed ->> 'buyer_legal_id']);
  v_supplier text[] := public.einvoice_company_keys(array[p_parsed ->> 'supplier_vat_id'], '{}');
  v_number text := upper(regexp_replace(p_parsed ->> 'number', '\s', '', 'g'));
  v_own text[];
begin
  select public.einvoice_company_keys(array_agg(o.vat_id), array_agg(o.legal_id)) into v_own
    from (select w.vat_id, w.legal_id from public.workspaces w where w.id = p_workspace_id
          union all
          select s.vat_id, s.legal_id from public.sites s where s.workspace_id = p_workspace_id) o;
  if not v_buyer && v_own and exists (
       select 1 from unnest(v_buyer) b join unnest(v_own) o on split_part(o, ':', 1) = split_part(b, ':', 1)) then
    return 'other_company';
  end if;
  if exists (select 1 from public.einvoice_inbox i
              where i.workspace_id = p_workspace_id and upper(regexp_replace(i.invoice_number, '\s', '', 'g')) = v_number
                and public.einvoice_company_keys(array[i.supplier_vat_id], '{}') && v_supplier)
     or exists (select 1 from public.purchase_documents d
                  join public.suppliers s on s.workspace_id = d.workspace_id and s.id = d.supplier_id
                 where d.workspace_id = p_workspace_id and upper(regexp_replace(d.original_reference, '\s', '', 'g')) = v_number
                   and public.einvoice_company_keys(array[s.tax_id_entered, s.tax_identifier], '{}') && v_supplier) then
    return 'already_here';
  end if;
  return null;
end;
$function$
