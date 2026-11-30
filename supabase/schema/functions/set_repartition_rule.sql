-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_repartition_rule(p_workspace_id uuid, p_rule jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if not public.feature_effective(p_workspace_id, 'expenseRepartition') then
    raise exception 'expense repartition is switched off in this space' using errcode = '55000';
  end if;
  if p_rule is null or jsonb_typeof(p_rule) <> 'object' then raise exception 'rule must be an object'; end if;
  if coalesce(p_rule->>'method', 'subscription') not in ('equal','subscription','usage','custom') then
    raise exception 'unknown method';
  end if;
  update public.workspaces
     set billing_rules = coalesce(billing_rules, '{}'::jsonb) || jsonb_build_object('repartition', p_rule)
   where id = p_workspace_id;
end;
$function$
