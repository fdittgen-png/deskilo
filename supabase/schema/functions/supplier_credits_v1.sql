-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_credits_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rows jsonb;
begin
  if public.mcp_is_delegated()
     or not coalesce(public.has_permission(p_workspace_id, 'viewFinances')
                     or public.has_permission(p_workspace_id, 'managePurchases'), false)
     or public.feature_effective(p_workspace_id, 'purchases') is not true then
    perform public.refuse('DKN01', null, 'supplier payables are not available');
  end if;
  select coalesce(jsonb_agg(public.purchase_credit_note_json(c.credit_document_id)
                            || jsonb_build_object('supplier_id', c.supplier_id, 'supplier_name', s.name)
                            order by public.purchase_supplier_credit_left(c.id) = 0, c.created_datetime desc, c.id), '[]'::jsonb)
    into v_rows
    from public.purchase_supplier_credits c
    join public.suppliers s on s.id = c.supplier_id
   where c.workspace_id = p_workspace_id
     and exists (select 1 from public.purchase_documents d where d.id = c.credit_document_id and d.state = 'approved');
  return jsonb_build_object('rows', v_rows);
end;
$function$
