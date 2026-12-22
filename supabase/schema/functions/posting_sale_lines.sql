-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_sale_lines(p_issuer_site_id uuid, p_day date, p_group text, p_net bigint, p_vat bigint, p_vat_role text, p_goods jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_net bigint := 0;
  v_vat bigint := 0;
  -- tax that waits for its tax point waits on one account, whatever its rate
  v_vat_group text := case when p_vat_role = 'vat_pending' then null else p_group end;
begin
  if public.posting_goods_role(p_issuer_site_id, 'revenue_goods', 'revenue', p_group, p_day) = 'revenue_goods' then
    v_net := (p_goods ->> 'net')::bigint;
    v_vat := (p_goods ->> 'vat')::bigint;
  end if;
  return public.posting_line(p_issuer_site_id, 'revenue', p_group, p_day, p_net - v_net, false)
      || public.posting_line(p_issuer_site_id, p_vat_role, v_vat_group, p_day, p_vat - v_vat, false)
      || public.posting_line(p_issuer_site_id, 'revenue_goods', p_group, p_day, v_net, false)
      || public.posting_line(p_issuer_site_id, p_vat_role, v_vat_group, p_day, v_vat, false);
end;
$function$
