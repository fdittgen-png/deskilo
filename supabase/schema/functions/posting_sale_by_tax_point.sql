-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_sale_by_tax_point(p_issuer_site_id uuid, p_day date, p_group text, p_net bigint, p_vat bigint, p_lines jsonb, p_percent numeric, p_category text, p_waits jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sold jsonb := public.posting_goods_part(p_lines, p_percent, p_category);
  v_goods bigint := 0;
  v_goods_wait boolean := coalesce(p_waits ? 'goods', false);
  v_rest_waits boolean := coalesce(p_waits ? 'rest', false);
begin
  if p_waits ? 'split' and v_goods_wait <> v_rest_waits then
    v_goods := public.posting_delivery_vat(p_lines, p_percent, p_category);
    return public.posting_sale_lines(p_issuer_site_id, p_day, p_group, p_net, 0, 'vat_output', v_sold || '{"vat": 0}')
        || public.posting_line(p_issuer_site_id, 'vat_output', p_group, p_day, case when v_goods_wait then p_vat - v_goods else v_goods end, false)
        || public.posting_line(p_issuer_site_id, 'vat_pending', null, p_day, case when v_goods_wait then v_goods else p_vat - v_goods end, false);
  end if;
  return public.posting_sale_lines(p_issuer_site_id, p_day, p_group, p_net, p_vat,
                                   case when v_rest_waits then 'vat_pending' else 'vat_output' end, v_sold);
end
$function$
