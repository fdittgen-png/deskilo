-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_sales_policy_v1(p_workspace_id uuid, p_scope text, p_id uuid, p_policy text, p_allowed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_scope is null or p_scope not in ('group', 'customer') or p_policy is null
     or p_policy not in ('partial_delivery', 'delivery_charges') then
    raise exception 'a known sales policy is set on a group or a customer' using errcode = 'DKQ06', detail = 'policies';
  end if;
  -- the group or the customer is the lock: two changes of one policy take turns
  if p_scope = 'group' then
    perform 1 from public.customer_groups g where g.id = p_id and g.workspace_id = p_workspace_id for update;
    if not found then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
  else
    perform 1 from public.members m
     where m.id = p_id and m.workspace_id = p_workspace_id and public.customer_record_kept(m) for update;
    if not found then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  end if;
  if p_allowed is null then
    delete from public.sales_policy_overrides o
     where o.workspace_id = p_workspace_id and o.scope = p_scope and o.policy = p_policy
       and coalesce(o.member_id, o.customer_group_id) = p_id;
  else
    update public.sales_policy_overrides o set allowed = p_allowed
     where o.workspace_id = p_workspace_id and o.scope = p_scope and o.policy = p_policy
       and coalesce(o.member_id, o.customer_group_id) = p_id;
    if not found then
      insert into public.sales_policy_overrides (workspace_id, scope, customer_group_id, member_id, policy, allowed)
      values (p_workspace_id, p_scope, case when p_scope = 'group' then p_id end, case when p_scope = 'customer' then p_id end,
              p_policy, p_allowed);
    end if;
  end if;
  return public.sales_policies_json(p_workspace_id, p_scope, p_id);
end;
$function$
