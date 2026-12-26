-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_policy_effective(p_workspace_id uuid, p_policy text, p_member_id uuid, p_order_policies jsonb, p_line_policies jsonb)
 RETURNS TABLE(allowed boolean, source text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select l.allowed, l.source
    from (
      select 1 as level, (p_line_policies ->> p_policy)::boolean as allowed, 'line' as source
      union all
      select 2, (p_order_policies ->> p_policy)::boolean, 'order'
      union all
      select case when v.scope = 'customer' then 3 else 4 end, v.allowed, v.scope
        from public.members m
        join public.sales_policy_overrides v on v.workspace_id = m.workspace_id
         and (v.member_id = m.id or v.customer_group_id = m.customer_group_id)
       where m.id = p_member_id and m.workspace_id = p_workspace_id and public.customer_record_kept(m) and v.policy = p_policy
      union all
      select 5, (public.setting_value_core(p_workspace_id, 'sales.' || p_policy) #>> '{}')::boolean,
             case when public.setting_origin(p_workspace_id, 'sales.' || p_policy) = 'default' then 'default' else 'workspace' end
    ) l
   where l.allowed is not null
   order by l.level
   limit 1;
$function$
