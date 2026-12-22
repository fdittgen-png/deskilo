-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_sole_decision(p_workspace_id uuid, p_member_id uuid, p_what text, p_amount_minor bigint, p_currency text, p_purchase_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.record_applied_event(p_workspace_id, 'sole_decision', p_member_id, p_member_id,
    (select jsonb_build_object('what', p_what, 'amount_cents', p_amount_minor, 'currency', p_currency,
                               'purchase_id', p_purchase_id, 'reference', d.original_reference)
       from public.purchase_documents d where d.id = p_purchase_id and d.workspace_id = p_workspace_id));
end;
$function$
