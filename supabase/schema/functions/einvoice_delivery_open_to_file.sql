-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_delivery_open_to_file(p_delivery_id uuid)
 RETURNS einvoice_deliveries
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_doc public.einvoice_deliveries;
  v_workspace uuid;
begin
  select d.workspace_id into v_workspace from public.einvoice_deliveries d where d.id = p_delivery_id;
  if v_workspace is null or public.mcp_is_delegated()
     or not (public.has_permission(v_workspace, 'approveExpenses') and public.has_permission(v_workspace, 'viewFinances')) then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(v_workspace, 'einvoiceCustomerDelivery') then
    raise exception 'e-invoicing is switched off in this space' using errcode = 'DKI14', detail = 'feature_off';
  end if;
  select * into v_doc from public.einvoice_deliveries d where d.id = p_delivery_id for update;
  return v_doc;
end;
$function$
