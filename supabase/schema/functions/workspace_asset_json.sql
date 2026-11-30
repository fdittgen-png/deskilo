-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_asset_json(a workspace_assets)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', a.id, 'revision', a.revision, 'asset_number', a.asset_number,
    'description', a.description, 'currency', a.currency,
    'acquisition_cost_cents', a.acquisition_cost_cents,
    'purchase_id', d.id, 'line_no', l.line_no, 'line_gross_cents', l.gross_cents,
    'supplier_name', (select s.name from public.suppliers s
                       where s.workspace_id = a.workspace_id and s.id = d.supplier_id),
    'original_reference', d.original_reference, 'original_date', d.original_date,
    'decision', a.decision, 'decision_basis', a.decision_basis, 'state', a.state,
    'available_for_use_on', a.available_for_use_on, 'site_id', a.site_id,
    'custodian_member_id', a.custodian_member_id, 'external_asset_id', a.external_asset_id,
    'decided_at', a.decided_at)
    from public.purchase_lines l
    join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
   where l.id = a.purchase_line_id and l.workspace_id = a.workspace_id;
$function$
