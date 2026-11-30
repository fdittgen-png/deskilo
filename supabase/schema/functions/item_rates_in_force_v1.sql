-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_rates_in_force_v1(p_workspace_id uuid)
 RETURNS TABLE(item_id uuid, vat_rate_id uuid, purchase_vat_rate_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() then
    raise exception 'not allowed to read the rates of the items' using errcode = 'DKN01';
  end if;
  if not public.is_member_of(p_workspace_id) then
    raise exception 'not allowed to read the rates of the items' using errcode = 'DKN01';
  end if;
  return query
    select s.id, r.sale, r.purchase
      from public.services s
      left join public.item_groups n on n.id = s.group_id
      left join public.item_groups q on q.id = n.parent_id
      cross join lateral (select coalesce(s.vat_rate_id, n.vat_rate_id, q.vat_rate_id) as sale,
                                 coalesce(s.default_purchase_vat_rate_id, n.default_purchase_vat_rate_id, q.default_purchase_vat_rate_id) as purchase) r
     where s.workspace_id = p_workspace_id and (r.sale is not null or r.purchase is not null);
end;
$function$
