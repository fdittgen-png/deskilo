-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_pass_holder_require(p_sale counter_receipts)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.members m where m.id = p_sale.financial_subject_id and m.workspace_id = p_sale.workspace_id and m.status = 'exited')
     and exists (select 1 from public.counter_receipt_lines l
                   join public.session_entitlement_products p on p.workspace_id = l.workspace_id and p.catalogue_item_id = l.item_id and p.active
                  where l.workspace_id = p_sale.workspace_id and l.receipt_id = p_sale.id
                    and case when p.legacy is null then public.feature_effective(p_sale.workspace_id, 'sessionPasses')
                             else public.use_catalogue_on(p_sale.workspace_id) end) then
    perform public.refuse('DKO07', '{"reason": "holder_left"}'::jsonb, 'a pass is not sold to somebody who left');
  end if;
end;
$function$
