-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_billing_rule(p_workspace_id uuid, p_key text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_rules jsonb;
begin
  if auth.uid() is null
     or not (public.has_permission(p_workspace_id, 'workspaceSettings')
             or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'only workspace settings managers may change the billing rules' using errcode = 'DKN01';
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{0,63}$' then
    raise exception 'unknown billing rule %', p_key using errcode = 'DKN02', detail = 'billing_rule';
  end if;
  -- 0 is "No plan", as members_subscription_pct_check allows it
  if p_key = 'new_member_defaults'
     and (p_value->>'subscription_pct') is not null
     and ((p_value->>'subscription_pct')::int < 0
          or (p_value->>'subscription_pct')::int > 100) then
    raise exception 'a new member''s subscription is a percentage between 0 and 100' using errcode = 'DKN02', detail = 'share';
  end if;
  update public.workspaces
     set billing_rules = jsonb_set(
           coalesce(billing_rules, '{}'::jsonb), array[p_key], p_value, true)
   where id = p_workspace_id
  returning billing_rules into v_rules;
  if v_rules is null then raise exception 'unknown workspace' using errcode = 'DKN02', detail = 'workspace'; end if;
  return v_rules;
end $function$
