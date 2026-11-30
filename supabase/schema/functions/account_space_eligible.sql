-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_space_eligible(p_user uuid, p_ref text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_user is null or not coalesce(public.workspace_network_ref_valid(p_ref), false) then
    return false;
  end if;
  if split_part(p_ref, ':', 1) = public.installation_id()::text then
    return exists (select 1 from public.workspaces w
                     join public.members m on m.workspace_id = w.id
                    where w.network_id = p_ref and m.user_id = p_user
                      and m.status in ('active', 'paused'));
  end if;
  return public.membership_fact_in_force(p_user, p_ref, array['active', 'paused']);
end;
$function$
