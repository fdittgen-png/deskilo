-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_discount_approvers_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.counter_actor(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', m.id, 'name', public.profile_full_name(p)) order by public.profile_full_name(p), m.id)
      from public.members m join public.profiles p on p.id = m.user_id
     where m.workspace_id = p_workspace_id and m.status = 'active'
       and public.member_has_permission(m.id, 'approveCounterDiscounts')), '[]'::jsonb);
end;
$function$
