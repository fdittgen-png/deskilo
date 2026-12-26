-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_item_codes_v1(p_workspace_id uuid, p_customer_id uuid DEFAULT NULL::uuid, p_item_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.billing_customers_readable(p_workspace_id) or public.has_permission(p_workspace_id, 'viewStock')
             or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to read the codes of customers' using errcode = 'DKN01';
  end if;
  if not public.customer_item_codes_on(p_workspace_id) then
    raise exception 'the codes of customers are off in this business' using errcode = 'DKG01';
  end if;
  if (p_customer_id is null) = (p_item_id is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', c.id, 'customer', jsonb_build_object('id', c.customer_id, 'name', n.name),
             'item', jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit, 'active', s.active),
             'variant', case when x.id is not null then
               jsonb_build_object('id', x.id, 'label', x.canonical, 'active', x.active) end,
             'unit', c.unit, 'code', c.code, 'kind', c.kind, 'preferred', c.preferred, 'active', c.active,
             'revision', c.revision)
           order by lower(n.name), c.customer_id, not c.active, not c.preferred, c.code collate "C", c.kind)
      from public.customer_item_codes c
      join public.services s on s.id = c.item_id
      left join public.item_variants x on x.id = c.variant_id
      left join public.billing_parties b on b.member_id = c.customer_id
     cross join lateral (select coalesce(nullif(btrim(b.company), ''),
                                         btrim(concat_ws(' ', b.first_name, b.last_name)), '') as name) n
     where c.workspace_id = p_workspace_id
       and (c.customer_id = p_customer_id or c.item_id = p_item_id)), '[]'::jsonb);
end;
$function$
