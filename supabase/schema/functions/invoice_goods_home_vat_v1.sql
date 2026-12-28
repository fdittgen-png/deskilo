-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_home_vat_v1(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- either right is enough: the one the reader holds is the one that is asked for
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'viewFinances') then 'viewFinances' else 'issueInvoices' end,
    p_refusal => 'you may not read who confirmed the VAT of this invoice');
  return (
    select coalesce(jsonb_agg(public.goods_home_vat_told(h) order by h.country_from collate "C", h.country_to collate "C"), '[]'::jsonb)
      from public.goods_home_vat_records h
     where h.workspace_id = p_workspace_id
       and h.id::text in (select l #>> '{commercial,home_vat,id}'
                            from public.invoices i
                            cross join lateral jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) l
                           where i.id = p_invoice_id and i.workspace_id = p_workspace_id));
end
$function$
