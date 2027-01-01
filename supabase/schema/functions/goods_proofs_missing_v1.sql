-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proofs_missing_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'viewFinances') then 'viewFinances' else 'issueInvoices' end,
    p_refusal => 'you may not read the proofs of invoices');
  return (
    select coalesce(jsonb_agg(jsonb_build_object('invoice_id', i.id, 'number', i.number, 'customer', i.member_name, 'day', w.day, 'due', w.due)
                              order by w.day, public.document_number_key(i.number) collate "C", i.number collate "C"), '[]'::jsonb)
      from public.invoices i
      cross join lateral (select x ->> 'day' as day, (x ->> 'due')::boolean as due from jsonb_array_elements(public.goods_proof_ways(i)) x
                           where jsonb_array_length(x -> 'missing') > 0 order by x ->> 'day', x ->> 'due' desc limit 1) w
     where i.workspace_id = p_workspace_id and i.lines @> '[{"commercial": {"tax_facts": {"free_of_vat": {}}}}]'::jsonb
       and public.goods_proofs_asked(i));
end
$function$
