-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_billing_rules(p_workspace_id uuid, p_rules jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.has_permission(p_workspace_id, 'workspaceSettings') or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'not allowed to change the workspace settings' using errcode = 'DKN01';
  end if;
  -- 0 is "No plan", as members_subscription_pct_check allows it
  if p_rules ? 'new_member_defaults' then
    if (p_rules->'new_member_defaults'->>'subscription_pct') is not null
       and ((p_rules->'new_member_defaults'->>'subscription_pct')::int < 0
            or (p_rules->'new_member_defaults'->>'subscription_pct')::int > 100) then
      raise exception 'a new member''s subscription is a percentage between 0 and 100' using errcode = 'DKN02', detail = 'share';
    end if;
  end if;
  update public.workspaces set billing_rules = coalesce(p_rules, '{}'::jsonb)
    where id = p_workspace_id;
end;
$function$
