-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_policies_v1(p_workspace_id uuid, p_scope text, p_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.billing_customers_readable(p_workspace_id) or public.customer_orders_readable(p_workspace_id)) then
    raise exception 'reading the sales policies needs the right to read customers or orders' using errcode = 'DKN01';
  end if;
  if p_scope is null or p_scope not in ('workspace', 'group', 'customer') then
    raise exception 'a sales policy is the business''s, a group''s or a customer''s' using errcode = 'DKQ06', detail = 'scope';
  end if;
  if p_scope = 'group' and not exists (select 1 from public.customer_groups g
                                        where g.id = p_id and g.workspace_id = p_workspace_id) then
    raise exception 'unknown customer group' using errcode = 'DKU12';
  end if;
  if p_scope = 'customer' and not exists (select 1 from public.members m
                                           where m.id = p_id and m.workspace_id = p_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  return public.sales_policies_json(p_workspace_id, p_scope, p_id);
end;
$function$
