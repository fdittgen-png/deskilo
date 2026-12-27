-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_discount_check(p_workspace_id uuid, p_order uuid, p_header jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_discount numeric := (p_header ->> 'discount_percent')::numeric;
  v_most numeric;
begin
  if v_discount is null then
    return;
  end if;
  v_most := (public.setting_value_core(p_workspace_id, 'sales.max_order_discount_percent') #>> '{}')::numeric;
  if v_discount > v_most and not exists (
       select 1 from public.customer_order_revisions r
        where r.order_id = p_order and r.status = 'confirmed' and r.superseded_at is null
          and (r.header ->> 'discount_percent')::numeric = v_discount) then
    raise exception 'the discount on the order is above the most the business allows' using errcode = 'DKQ14',
      detail = 'discount_percent:' || v_most;
  end if;
end
$function$
