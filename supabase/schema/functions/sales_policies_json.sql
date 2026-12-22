-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_policies_json(p_workspace_id uuid, p_scope text, p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_object_agg(k.policy, jsonb_build_object('own', o.allowed,
           'allowed', case when p_scope = 'group' then coalesce(o.allowed, e.allowed) else e.allowed end,
           'source', case when p_scope = 'group' and o.allowed is not null then 'group' else e.source end))
    from (values ('partial_delivery'), ('delivery_charges')) k (policy)
    left join public.sales_policy_overrides o on o.workspace_id = p_workspace_id and o.policy = k.policy
     and o.scope = p_scope and coalesce(o.member_id, o.customer_group_id) = p_id
    -- a group has no customer to ask for: without a word of its own it is the business's
   cross join lateral public.sales_policy_effective(p_workspace_id, k.policy,
     case when p_scope = 'customer' then p_id end, null, null) e;
$function$
