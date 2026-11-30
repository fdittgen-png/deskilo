-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_field_visible_to(p_owner uuid, p_field text, p_viewer uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_audience text;
begin
  if p_owner is null or p_viewer is null then return false; end if;
  if p_owner = p_viewer then return true; end if;
  -- #2211: a block, either way, removes every field and the reachability.
  if public.account_blocked_between(p_owner, p_viewer) then return false; end if;
  v_audience := public.account_audience_of(p_owner, p_field);
  if v_audience = 'signed_in' then return true; end if;
  if v_audience = 'my_spaces' then
    return exists (
      select 1 from public.members a
        join public.members b on b.workspace_id = a.workspace_id
       where a.user_id = p_owner and b.user_id = p_viewer
         and a.status in ('active', 'paused')
         and b.status in ('active', 'paused'))
      or exists (
      select 1 from public.membership_facts f
       where f.user_id = p_owner and f.status in ('active', 'paused')
         and public.membership_fact_in_force(p_owner, f.network_id, array['active', 'paused'])
         and public.membership_fact_in_force(p_viewer, f.network_id, array['active', 'paused']));
  end if;
  if v_audience = 'chosen_spaces' then
    return exists (
      select 1 from public.account_field_audience_spaces s
        join public.members a on a.workspace_id = s.workspace_id
         and a.user_id = p_owner and a.status in ('active', 'paused')
        join public.members b on b.workspace_id = s.workspace_id
         and b.user_id = p_viewer and b.status in ('active', 'paused')
       where s.user_id = p_owner and s.field = p_field)
      or exists (
      select 1 from public.account_field_audience_spaces s
       where s.user_id = p_owner and s.field = p_field and s.workspace_id is null
         and public.membership_fact_in_force(p_owner, s.workspace_network_id, array['active', 'paused'])
         and public.membership_fact_in_force(p_viewer, s.workspace_network_id, array['active', 'paused']));
  end if;
  return false;
end;
$function$
