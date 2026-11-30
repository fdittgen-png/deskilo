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
    raise exception 'unknown billing rule %', p_key;
  end if;
  -- `members_subscription_pct_check` is 1..100, so a stored zero could
  -- never be applied to anybody. #1279 S1 is what makes zero legal, and
  -- the "no subscription cannot be pay-as-you-go" pairing belongs there.
  if p_key = 'new_member_defaults'
     and (p_value->>'subscription_pct') is not null
     and ((p_value->>'subscription_pct')::int < 1
          or (p_value->>'subscription_pct')::int > 100) then
    raise exception 'a new member''s subscription is a percentage between 1 and 100';
  end if;
  update public.workspaces
     set billing_rules = jsonb_set(
           coalesce(billing_rules, '{}'::jsonb), array[p_key], p_value, true)
   where id = p_workspace_id
  returning billing_rules into v_rules;
  if v_rules is null then raise exception 'unknown workspace'; end if;
  return v_rules;
end $function$
